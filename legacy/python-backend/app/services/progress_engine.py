"""Deterministic roadmap status calculations.

This module deliberately contains no AI calls.  It is the single source of
truth for planned-vs-actual values presented to the UI and supplied to Ollama.
"""
from datetime import date, timedelta

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import Goal, Roadmap, RoadmapItem, Milestone, StudySession, Task

NEGLECT_DAYS = 3


def _items(db: Session, roadmap_id: str):
    return list(db.scalars(
        select(RoadmapItem)
        .join(Milestone, RoadmapItem.milestone_id == Milestone.id)
        .where(Milestone.roadmap_id == roadmap_id)
        .order_by(Milestone.order_index, RoadmapItem.order_index)
    ))


def roadmap_status(db: Session, roadmap: Roadmap, today: date | None = None) -> dict:
    today = today or date.today()
    items = [item for item in _items(db, roadmap.id) if item.status != "cancelled"]
    total = len(items)
    completed = sum(item.status == "completed" for item in items)
    planned = sum(bool(item.planned_date and item.planned_date <= today.isoformat()) for item in items)
    completed_by_today = sum(
        bool(item.status == "completed" and item.completion_date and item.completion_date <= today.isoformat())
        for item in items
    )
    delay = max(planned - completed_by_today, 0)
    expected = (planned / total * 100) if total else 0
    actual = (completed / total * 100) if total else 0
    overdue = bool(roadmap.target_date and roadmap.target_date < today.isoformat() and completed < total)
    recent_cutoff = today - timedelta(days=NEGLECT_DAYS)
    item_ids = [item.id for item in items]
    last_activity = None
    if item_ids:
        last_activity = db.scalar(select(StudySession.started_at).where(
            StudySession.roadmap_item_id.in_(item_ids)
        ).order_by(StudySession.started_at.desc()).limit(1))
    completed_dates = [item.completion_date for item in items if item.completion_date]
    if completed_dates:
        completed_last = max(date.fromisoformat(value) for value in completed_dates)
        if last_activity is None or completed_last > last_activity.date():
            last_activity = completed_last
    last_day = last_activity.date() if hasattr(last_activity, "date") else last_activity
    roadmap_started = roadmap.created_at.date() if roadmap.created_at else today
    neglected = bool(total and roadmap.status == "active" and roadmap_started < recent_cutoff and (last_day is None or last_day < recent_cutoff))
    at_risk = bool(
        not overdue and roadmap.target_date and delay > 0 and actual < expected and
        (date.fromisoformat(roadmap.target_date) - today).days <= max(delay * 2, 3)
    )
    if roadmap.status == "paused":
        state = "PAUSED"
    elif total == 0:
        state = "EMPTY"
    elif completed == total:
        state = "COMPLETED"
    elif overdue:
        state = "OVERDUE"
    elif at_risk:
        state = "AT_RISK"
    elif neglected:
        state = "NEGLECTED"
    elif actual < expected:
        state = "BEHIND"
    else:
        state = "ON_TRACK"
    return {
        "roadmap_id": roadmap.id, "goal_id": roadmap.goal_id, "title": roadmap.title,
        "total_items": total, "completed_items": completed,
        "progress_percent": round(actual, 1), "expected_progress_percent": round(expected, 1),
        "planned_by_today": planned, "completed_by_today": completed_by_today,
        "delay_items": delay, "status": state, "overdue": overdue,
        "neglected": neglected, "at_risk": at_risk,
    }


def today_progress(db: Session, today: date | None = None) -> dict:
    today = today or date.today()
    roadmaps = list(db.scalars(select(Roadmap).where(Roadmap.status == "active")))
    statuses = [roadmap_status(db, roadmap, today) for roadmap in roadmaps]
    targets = []
    for roadmap in roadmaps:
        for item in _items(db, roadmap.id):
            if item.status in {"pending", "in_progress"} and item.planned_date == today.isoformat():
                targets.append({"id": item.id, "title": item.title, "roadmap_id": roadmap.id, "goal_id": roadmap.goal_id})
    overdue = [status for status in statuses if status["overdue"]]
    attention = [status for status in statuses if status["status"] in {"BEHIND", "AT_RISK", "NEGLECTED", "OVERDUE"}]
    # Stable, explainable priority ordering.  AI may describe this result but
    # never chooses it.
    open_tasks = list(db.scalars(select(Task).where(Task.status.in_(["pending", "in_progress"]))))
    overdue_tasks = [task for task in open_tasks if task.due_at and task.due_at.date() < today and task.priority == "high"]
    timed_tasks = [task for task in open_tasks if task.due_at and task.due_at.date() == today]
    important_tasks = [task for task in open_tasks if task.priority == "high"]
    if overdue_tasks:
        task = sorted(overdue_tasks, key=lambda x: x.due_at)[0]
        primary = {"id": task.id, "title": task.title, "type": "task", "reason": "overdue high-priority task"}
    elif targets:
        primary = {**targets[0], "type": "roadmap_item", "reason": "today's roadmap target"}
    elif timed_tasks:
        task = sorted(timed_tasks, key=lambda x: x.due_at)[0]
        primary = {"id": task.id, "title": task.title, "type": "task", "reason": "task due today"}
    elif important_tasks:
        task = sorted(important_tasks, key=lambda x: x.due_at.date() if x.due_at else date.max)[0]
        primary = {"id": task.id, "title": task.title, "type": "task", "reason": "important unfinished task"}
    else:
        primary = None
    return {"date": today.isoformat(), "today_targets": targets, "primary_next_action": primary,
            "overdue": overdue, "attention": attention, "roadmap_statuses": statuses}
