from collections import defaultdict
from datetime import date, datetime, timedelta, timezone

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import DistractionLog, Event, Expense, Plan, Task, Roadmap, RecoveryAction, StudySession, GoalActivity, RoadmapItem


def day_bounds(day: date):
    start = datetime(day.year, day.month, day.day, tzinfo=timezone.utc)
    return start, start + timedelta(days=1)


def daily_summary(db: Session, day: date):
    start, end = day_bounds(day)
    plans = list(db.scalars(select(Plan).where(Plan.planned_start >= start, Plan.planned_start < end)).all())
    events = list(db.scalars(select(Event).where(Event.start_at >= start, Event.start_at < end, Event.deleted.is_(False))).all())
    tasks = list(db.scalars(select(Task).where(Task.due_at >= start, Task.due_at < end)).all())
    expenses = list(db.scalars(select(Expense).where(Expense.spent_at >= start, Expense.spent_at < end)).all())
    distractions = list(db.scalars(select(DistractionLog).where(DistractionLog.started_at >= start, DistractionLog.started_at < end)).all())

    planned = sum((p.planned_minutes or 0) for p in plans)
    actual = sum((e.duration_minutes or 0) for e in events)
    completed_tasks = sum(1 for t in tasks if t.status == "completed")
    total_tasks = len(tasks)
    return {
        "date": day.isoformat(),
        "planned_minutes": planned,
        "actual_minutes": actual,
        "variance_minutes": actual - planned,
        "planned_gap_minutes": max(planned - actual, 0),
        "completed_tasks": completed_tasks,
        "total_tasks": total_tasks,
        "expenses_by_currency": {currency: sum(item.amount for item in expenses if item.currency == currency) for currency in {item.currency for item in expenses}},
        "expense_count": len(expenses),
        "distraction_minutes": sum(item.duration_minutes for item in distractions),
        "distraction_by_category_minutes": {category: sum(item.duration_minutes for item in distractions if item.category == category) for category in {item.category for item in distractions}},
    }


def planned_vs_actual(db: Session, start: date, end: date):
    rows = []
    cursor = start
    while cursor <= end:
        rows.append(daily_summary(db, cursor))
        cursor += timedelta(days=1)
    return rows


def timeline(db: Session, day: date):
    start, end = day_bounds(day)
    events = db.scalars(
        select(Event).where(Event.start_at >= start, Event.start_at < end, Event.deleted.is_(False)).order_by(Event.start_at)
    ).all()
    plans = db.scalars(
        select(Plan).where(Plan.planned_start >= start, Plan.planned_start < end).order_by(Plan.planned_start)
    ).all()
    return [
        *[
            {"type": "plan", "id": p.id, "title": p.title, "start_at": p.planned_start, "duration_minutes": p.planned_minutes, "category": p.category, "status": p.status}
            for p in plans
        ],
        *[
            {"type": "event", "id": e.id, "title": e.title, "start_at": e.start_at, "duration_minutes": e.duration_minutes, "category": e.category, "status": e.status}
            for e in events
        ],
    ]

def weekly_report(db: Session, week_start: date):
    days = planned_vs_actual(db, week_start, week_start + timedelta(days=6))
    category_minutes = defaultdict(int)
    start, end = day_bounds(week_start)
    end = end + timedelta(days=6)
    events = db.scalars(select(Event).where(Event.start_at >= start, Event.start_at < end, Event.deleted.is_(False))).all()
    for e in events:
        category_minutes[e.category] += e.duration_minutes or 0
    total_planned = sum(d["planned_minutes"] for d in days)
    total_actual = sum(d["actual_minutes"] for d in days)
    from app.services.progress_engine import roadmap_status
    roadmap_statuses = [roadmap_status(db, roadmap, week_start + timedelta(days=6)) for roadmap in db.scalars(select(Roadmap).where(Roadmap.status == "active"))]
    recoveries = db.scalars(select(RecoveryAction).where(RecoveryAction.created_at >= start, RecoveryAction.created_at < end)).all()
    return {
        "week_start": week_start.isoformat(),
        "week_end": (week_start + timedelta(days=6)).isoformat(),
        "days": days,
        "total_planned_minutes": total_planned,
        "total_actual_minutes": total_actual,
        "total_distraction_minutes": sum(day["distraction_minutes"] for day in days),
        "variance_minutes": total_actual - total_planned,
        "completion_ratio": round(total_actual / total_planned, 3) if total_planned else None,
        "actual_by_category_minutes": dict(sorted(category_minutes.items(), key=lambda x: x[1], reverse=True)),
        "roadmap_planned_percent": round(sum(x["expected_progress_percent"] for x in roadmap_statuses) / len(roadmap_statuses), 1) if roadmap_statuses else 0,
        "roadmap_actual_percent": round(sum(x["progress_percent"] for x in roadmap_statuses) / len(roadmap_statuses), 1) if roadmap_statuses else 0,
        "roadmap_delay_items": sum(x["delay_items"] for x in roadmap_statuses),
        "overdue_roadmaps": sum(x["overdue"] for x in roadmap_statuses),
        "neglected_roadmaps": sum(x["neglected"] for x in roadmap_statuses),
        "postponed_actions": len(recoveries),
        "roadmap_statuses": roadmap_statuses,
    }


def study_dashboard(db: Session, days: int = 28):
    """Study-first analytics, derived from recorded sessions and roadmap work."""
    today = date.today()
    start_day = today - timedelta(days=days - 1)
    start, _ = day_bounds(start_day)
    _, end = day_bounds(today)
    sessions = list(db.scalars(select(StudySession).where(StudySession.started_at >= start, StudySession.started_at < end)))
    activities = list(db.scalars(select(GoalActivity).where(GoalActivity.occurred_at >= start, GoalActivity.occurred_at < end)))
    completed_items = list(db.scalars(select(RoadmapItem).where(RoadmapItem.status == "completed", RoadmapItem.completion_date >= start_day.isoformat(), RoadmapItem.completion_date <= today.isoformat())))
    daily = []
    subject_minutes = defaultdict(int)
    for offset in range(days):
        day = start_day + timedelta(days=offset)
        session_minutes = sum(s.duration_minutes for s in sessions if s.started_at.date() == day)
        activity_minutes = sum(a.duration_minutes for a in activities if a.activity_date == day.isoformat())
        completed = sum(1 for item in completed_items if item.completion_date == day.isoformat())
        daily.append({"date": day.isoformat(), "focus_minutes": session_minutes, "goal_minutes": activity_minutes, "completed_actions": completed})
    for session in sessions:
        subject_minutes[session.subject] += session.duration_minutes
    active_days = {row["date"] for row in daily if row["focus_minutes"] or row["goal_minutes"] or row["completed_actions"]}
    anchor = today
    streak = 0
    while anchor.isoformat() in active_days:
        streak += 1
        anchor -= timedelta(days=1)
    return {
        "period_days": days, "start_date": start_day.isoformat(), "end_date": today.isoformat(),
        "focus_minutes": sum(s.duration_minutes for s in sessions),
        "goal_minutes": sum(a.duration_minutes for a in activities),
        "completed_actions": len(completed_items), "active_days": len(active_days), "study_streak": streak,
        "daily": daily,
        "subjects": [{"subject": name, "minutes": minutes} for name, minutes in sorted(subject_minutes.items(), key=lambda value: value[1], reverse=True)[:6]],
    }
