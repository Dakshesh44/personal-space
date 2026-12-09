from datetime import date, datetime, timedelta, timezone
from hashlib import sha256
import secrets

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import ValidationError
from sqlalchemy import delete, func, or_, select, text
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from app.api.deps import require_browser_token, require_local_api_key
from app.db.base import get_db
from app.models import (ActivityCategoryOverride, BrowserActivity, BrowserProfile, BrowserTrackingControl, DailyReflection, Device, DistractionLog, Event, Expense, Goal, GoalActivity, Habit, HabitLog, HealthLog, MedicineRecord, Note, Plan, Project, ReadingSession, StudySession, SyncRecord, Task, TaskSubtask, Roadmap, Milestone, RoadmapItem, CheckIn, AIInteraction, RecoveryAction, Exam, ExamTopic, Reminder)
from app.schemas.common import (
    AIActionApply, AIActionQuery, AIActionResponse, AIQuery, AIResponse, DistractionLogCreate, DistractionLogRead, EventCreate, EventRead, ExpenseCreate, ExpenseRead, GoalCreate, GoalRead, GoalUpdate, HabitCreate, HabitRead, HabitUpdate, HealthLogCreate, HealthLogRead,
    GoalActivityCreate, GoalActivityRead, MedicineCreate, MedicineRead, MedicineUpdate, NoteCreate, NoteRead, PlanCreate, PlanRead, ProjectCreate, ProjectRead,
    ReadingSessionCreate, ReadingSessionRead, ReflectionCreate, ReflectionRead, StudySessionCreate, StudySessionRead,
    SyncBatch, TaskCreate, TaskRead, TaskSubtaskCreate, TaskSubtaskRead, TaskSubtaskUpdate, TaskUpdate, EventUpdate, DeviceCreate, DeviceRead, NoteUpdate, ProjectUpdate,
    PlanUpdate, ExamCreate, ExamRead, ExamUpdate, ExamTopicCreate, ExamTopicRead, ExamTopicUpdate,
    RoadmapCreate, RoadmapRead, RoadmapUpdate, RoadmapGenerateRequest, MilestoneCreate, MilestoneRead,
    RoadmapItemCreate, RoadmapItemRead, RoadmapItemUpdate, CheckInCreate, CheckInRead,
    FocusSessionCreate, FocusSessionRead,
    RecoveryRequest, AIChatRequest, AIChatResponse,
    AIOrchestrateRequest, AIOrchestrateResponse, ReminderCreate, ReminderRead, ReminderUpdate,
    BrowserProfileUpsert, BrowserActivityBatch, BrowserTrackingControlUpdate,
)
from app.services.analytics import daily_summary, planned_vs_actual, timeline, study_dashboard
from app.services.activity_categories import CATEGORIES, classify_app, classify_domain
from app.services.progress_engine import roadmap_status, today_progress
from app.services.recovery import apply_recovery
from app.services.ollama import OllamaService
from app.services.ai_orchestrator import PersonalAssistantOrchestrator
from app.services.sync import apply_batch

router = APIRouter(dependencies=[Depends(require_local_api_key)])
browser_router = APIRouter()


@router.get("/health")
def health():
    return {"status": "ok", "service": "personal-space-local"}


@router.get("/health/ready")
def readiness(db: Session = Depends(get_db)):
    try:
        db.execute(text("SELECT 1"))
    except SQLAlchemyError as exc:
        raise HTTPException(503, "Database is not ready") from exc
    return {"status": "ok", "service": "personal-space-local", "database": "ok"}


@router.post("/devices", response_model=DeviceRead)
def register_device(payload: DeviceCreate, db: Session = Depends(get_db)):
    obj = db.get(Device, payload.id)
    now = datetime.now(timezone.utc)
    if obj:
        for key, value in payload.model_dump().items():
            setattr(obj, key, value)
        obj.active = True
        obj.last_seen_at = now
    else:
        obj = Device(**payload.model_dump(), last_seen_at=now)
        db.add(obj)
    db.commit(); db.refresh(obj)
    return obj


@router.get("/devices", response_model=list[DeviceRead])
def list_devices(db: Session = Depends(get_db)):
    return db.scalars(select(Device).order_by(Device.updated_at.desc())).all()


@router.post("/devices/{device_id}/heartbeat")
def device_heartbeat(device_id: str, db: Session = Depends(get_db)):
    obj = db.get(Device, device_id)
    if not obj or not obj.active:
        raise HTTPException(404, "Device not found")
    obj.last_seen_at = datetime.now(timezone.utc)
    db.commit()
    return {"ok": True, "device_id": device_id, "last_seen_at": obj.last_seen_at}


@router.post("/events", response_model=EventRead)
def create_event(payload: EventCreate, db: Session = Depends(get_db)):
    obj = Event(**payload.model_dump())
    db.add(obj); db.commit(); db.refresh(obj)
    return obj


@router.get("/events", response_model=list[EventRead])
def list_events(db: Session = Depends(get_db), limit: int = Query(100, ge=1, le=500)):
    return db.scalars(select(Event).where(Event.deleted.is_(False)).order_by(Event.start_at.desc()).limit(limit)).all()


@router.patch("/events/{event_id}", response_model=EventRead)
def update_event(event_id: str, payload: EventUpdate, db: Session = Depends(get_db)):
    obj = db.get(Event, event_id)
    if not obj or obj.deleted:
        raise HTTPException(404, "Event not found")
    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(obj, key, value)
    db.commit(); db.refresh(obj); return obj


@router.delete("/events/{event_id}")
def delete_event(event_id: str, db: Session = Depends(get_db)):
    obj = db.get(Event, event_id)
    if not obj:
        raise HTTPException(404, "Event not found")
    obj.deleted = True
    db.commit()
    return {"deleted": True, "id": event_id}


@router.post("/reminders", response_model=ReminderRead)
def create_reminder(payload: ReminderCreate, db: Session = Depends(get_db)):
    reminder = Reminder(**payload.model_dump())
    db.add(reminder); db.commit(); db.refresh(reminder)
    return reminder


@router.get("/reminders", response_model=list[ReminderRead])
def list_reminders(db: Session = Depends(get_db)):
    return db.scalars(select(Reminder).order_by(Reminder.remind_at)).all()


@router.patch("/reminders/{reminder_id}", response_model=ReminderRead)
def update_reminder(reminder_id: str, payload: ReminderUpdate, db: Session = Depends(get_db)):
    reminder = db.get(Reminder, reminder_id)
    if not reminder:
        raise HTTPException(404, "Reminder not found")
    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(reminder, key, value)
    db.commit(); db.refresh(reminder)
    return reminder


@router.post("/reminders/{reminder_id}/dismiss", response_model=ReminderRead)
def dismiss_reminder(reminder_id: str, db: Session = Depends(get_db)):
    reminder = db.get(Reminder, reminder_id)
    if not reminder:
        raise HTTPException(404, "Reminder not found")
    if reminder.recurrence == "none":
        reminder.enabled = False
    else:
        now = datetime.now(timezone.utc)
        scheduled = reminder.remind_at
        if scheduled.tzinfo is None:
            scheduled = scheduled.replace(tzinfo=timezone.utc)
        step = timedelta(days=1 if reminder.recurrence == "daily" else 7)
        while scheduled <= now:
            scheduled += step
        reminder.remind_at = scheduled
    db.commit(); db.refresh(reminder)
    return reminder


@router.post("/reminders/{reminder_id}/snooze", response_model=ReminderRead)
def snooze_reminder(reminder_id: str, minutes: int = Query(10, ge=1, le=1440), db: Session = Depends(get_db)):
    reminder = db.get(Reminder, reminder_id)
    if not reminder:
        raise HTTPException(404, "Reminder not found")
    reminder.remind_at = datetime.now(timezone.utc) + timedelta(minutes=minutes)
    reminder.enabled = True
    db.commit(); db.refresh(reminder)
    return reminder


@router.delete("/reminders/{reminder_id}")
def delete_reminder(reminder_id: str, db: Session = Depends(get_db)):
    reminder = db.get(Reminder, reminder_id)
    if not reminder:
        raise HTTPException(404, "Reminder not found")
    db.delete(reminder); db.commit()
    return {"deleted": True, "id": reminder_id}


@router.post("/tasks", response_model=TaskRead)
def create_task(payload: TaskCreate, db: Session = Depends(get_db)):
    obj = Task(**payload.model_dump()); db.add(obj); db.commit(); db.refresh(obj); return obj


@router.get("/tasks", response_model=list[TaskRead])
def list_tasks(db: Session = Depends(get_db)):
    return db.scalars(select(Task).order_by(Task.status, Task.due_at)).all()


@router.patch("/tasks/{task_id}", response_model=TaskRead)
def update_task(task_id: str, payload: TaskUpdate, db: Session = Depends(get_db)):
    obj = db.get(Task, task_id)
    if not obj: raise HTTPException(404, "Task not found")
    was_completed = obj.status == "completed"
    was_cancelled = obj.status == "cancelled"
    changes = payload.model_dump(exclude_unset=True)
    for key, value in changes.items(): setattr(obj, key, value)
    if not was_completed and obj.status == "completed":
        db.add(Event(
            title=f"Completed task: {obj.title}",
            category="task",
            start_at=datetime.now(timezone.utc),
            status="logged",
        ))
    elif not was_cancelled and obj.status == "cancelled":
        db.add(Event(
            title=f"Cancelled task: {obj.title}",
            category="task",
            start_at=datetime.now(timezone.utc),
            status="logged",
        ))
    db.commit(); db.refresh(obj); return obj


@router.delete("/tasks/{task_id}")
def delete_task(task_id: str, db: Session = Depends(get_db)):
    obj = db.get(Task, task_id)
    if not obj: raise HTTPException(404, "Task not found")
    db.delete(obj); db.commit(); audit_record(db, "delete", "task", task_id); db.commit()
    return {"deleted": True, "id": task_id}


@router.post("/tasks/{task_id}/subtasks", response_model=TaskSubtaskRead)
def create_task_subtask(task_id: str, payload: TaskSubtaskCreate, db: Session = Depends(get_db)):
    if not db.get(Task, task_id): raise HTTPException(404, "Task not found")
    obj = TaskSubtask(task_id=task_id, title=payload.title.strip())
    db.add(obj); db.commit(); db.refresh(obj)
    return obj


@router.get("/tasks/{task_id}/subtasks", response_model=list[TaskSubtaskRead])
def list_task_subtasks(task_id: str, db: Session = Depends(get_db)):
    if not db.get(Task, task_id): raise HTTPException(404, "Task not found")
    return db.scalars(select(TaskSubtask).where(TaskSubtask.task_id == task_id).order_by(TaskSubtask.created_at)).all()


@router.get("/subtasks", response_model=list[TaskSubtaskRead])
def list_subtasks(db: Session = Depends(get_db), limit: int = Query(500, ge=1, le=1000)):
    return db.scalars(select(TaskSubtask).order_by(TaskSubtask.created_at.desc()).limit(limit)).all()


@router.patch("/subtasks/{subtask_id}", response_model=TaskSubtaskRead)
def update_task_subtask(subtask_id: str, payload: TaskSubtaskUpdate, db: Session = Depends(get_db)):
    obj = db.get(TaskSubtask, subtask_id)
    if not obj: raise HTTPException(404, "Subtask not found")
    changes = payload.model_dump(exclude_unset=True)
    for key, value in changes.items(): setattr(obj, key, value)
    if "status" in changes:
        obj.completed_at = datetime.now(timezone.utc) if obj.status == "completed" else None
    db.commit(); db.refresh(obj)
    return obj


@router.delete("/subtasks/{subtask_id}")
def delete_task_subtask(subtask_id: str, db: Session = Depends(get_db)):
    obj = db.get(TaskSubtask, subtask_id)
    if not obj: raise HTTPException(404, "Subtask not found")
    db.delete(obj); db.commit()
    return {"deleted": True, "id": subtask_id}


_GOAL_PERIOD_RANK = {"yearly": 4, "quarterly": 3, "monthly": 2, "weekly": 1, "daily": 0}


def _validate_goal_parent(period: str, parent_goal_id: str | None, db: Session):
    if not parent_goal_id: return
    parent = db.get(Goal, parent_goal_id)
    if not parent: raise HTTPException(404, "Parent goal not found")
    if _GOAL_PERIOD_RANK[parent.period] <= _GOAL_PERIOD_RANK[period]:
        raise HTTPException(422, "A goal can only be nested under a broader time period")


@router.post("/goals", response_model=GoalRead)
def create_goal(payload: GoalCreate, db: Session = Depends(get_db)):
    _validate_goal_parent(payload.period, payload.parent_goal_id, db)
    obj = Goal(**payload.model_dump())
    db.add(obj); db.commit(); db.refresh(obj)
    return obj


@router.get("/goals", response_model=list[GoalRead])
def list_goals(db: Session = Depends(get_db)):
    return db.scalars(select(Goal).order_by(Goal.target_date, Goal.period, Goal.created_at)).all()


@router.patch("/goals/{goal_id}", response_model=GoalRead)
def update_goal(goal_id: str, payload: GoalUpdate, db: Session = Depends(get_db)):
    obj = db.get(Goal, goal_id)
    if not obj: raise HTTPException(404, "Goal not found")
    changes = payload.model_dump(exclude_unset=True)
    period = changes.get("period", obj.period)
    parent_id = changes.get("parent_goal_id", obj.parent_goal_id)
    _validate_goal_parent(period, parent_id, db)
    if parent_id == goal_id: raise HTTPException(422, "A goal cannot be its own parent")
    for key, value in changes.items(): setattr(obj, key, value)
    db.commit(); db.refresh(obj)
    return obj


@router.delete("/goals/{goal_id}")
def delete_goal(goal_id: str, db: Session = Depends(get_db)):
    obj = db.get(Goal, goal_id)
    if not obj: raise HTTPException(404, "Goal not found")
    if db.scalar(select(Goal.id).where(Goal.parent_goal_id == goal_id).limit(1)):
        raise HTTPException(409, "Move or delete child goals first")
    db.execute(delete(GoalActivity).where(GoalActivity.goal_id == goal_id))
    db.delete(obj); db.commit()
    return {"deleted": True, "id": goal_id}


@router.post("/goals/{goal_id}/activities", response_model=GoalActivityRead)
def create_goal_activity(goal_id: str, payload: GoalActivityCreate, db: Session = Depends(get_db)):
    goal = db.get(Goal, goal_id)
    if not goal:
        raise HTTPException(404, "Goal not found")
    if payload.category == "goal_checkin":
        existing = db.scalar(
            select(GoalActivity)
            .where(
                GoalActivity.goal_id == goal_id,
                GoalActivity.activity_date == payload.activity_date,
                GoalActivity.category == "goal_checkin",
            )
            .limit(1)
        )
        if existing:
            return existing
    occurred_at = payload.occurred_at
    if occurred_at.tzinfo is None:
        occurred_at = occurred_at.replace(tzinfo=timezone.utc)
    activity = GoalActivity(goal_id=goal_id, **payload.model_dump(exclude={"occurred_at"}), occurred_at=occurred_at)
    event = Event(
        title=f"{goal.title}: {payload.activity[:150]}",
        category=payload.category,
        start_at=occurred_at,
        duration_minutes=payload.duration_minutes,
        status="logged",
        notes=payload.activity,
    )
    db.add_all([activity, event])
    db.commit()
    db.refresh(activity)
    return activity


@router.get("/goals/{goal_id}/activities", response_model=list[GoalActivityRead])
def list_goal_activities(goal_id: str, db: Session = Depends(get_db), limit: int = Query(200, ge=1, le=1000)):
    if not db.get(Goal, goal_id):
        raise HTTPException(404, "Goal not found")
    return db.scalars(
        select(GoalActivity)
        .where(GoalActivity.goal_id == goal_id)
        .order_by(GoalActivity.occurred_at.desc())
        .limit(limit)
    ).all()


@router.get("/goals/{goal_id}/progress")
def get_goal_progress(
    goal_id: str,
    today: date | None = Query(default=None),
    db: Session = Depends(get_db),
):
    if not db.get(Goal, goal_id):
        raise HTTPException(404, "Goal not found")
    rows = db.scalars(
        select(GoalActivity.activity_date)
        .where(GoalActivity.goal_id == goal_id, GoalActivity.category != "goal_failed")
        .distinct()
        .order_by(GoalActivity.activity_date.desc())
    ).all()
    today = today or date.today()
    active_days = {date.fromisoformat(value) for value in rows}
    streak_anchor = today if today in active_days else today - timedelta(days=1)
    streak = 0
    while streak_anchor - timedelta(days=streak) in active_days:
        streak += 1
    longest_streak = 0
    running_streak = 0
    previous_day = None
    for activity_day in sorted(active_days):
        running_streak = (
            running_streak + 1
            if previous_day is not None and activity_day == previous_day + timedelta(days=1)
            else 1
        )
        longest_streak = max(longest_streak, running_streak)
        previous_day = activity_day
    goal = db.get(Goal, goal_id)
    tracking_start = goal.created_at.date() if goal and goal.created_at else today
    tracked_days = max((today - tracking_start).days + 1, 1)
    return {
        "goal_id": goal_id,
        "activity_days": len(active_days),
        "activity_count_today": db.scalar(
            select(func.count(GoalActivity.id)).where(
                GoalActivity.goal_id == goal_id,
                GoalActivity.activity_date == today.isoformat(),
                GoalActivity.category != "goal_failed",
            )
        ) or 0,
        "current_streak": streak,
        "longest_streak": longest_streak,
        "tracking_days": tracked_days,
        "missed_days": max(tracked_days - len(active_days), 0),
        "last_activity_date": rows[0] if rows else None,
    }


@router.get("/goals/{goal_id}/overview")
def get_goal_overview(goal_id: str, db: Session = Depends(get_db)):
    """Everything needed for the expanded goal view, in one small request."""
    goal = db.get(Goal, goal_id)
    if not goal:
        raise HTTPException(404, "Goal not found")
    activities = list(db.scalars(select(GoalActivity).where(GoalActivity.goal_id == goal_id)
        .order_by(GoalActivity.occurred_at.desc()).limit(100)))
    checkins = list(db.scalars(select(CheckIn).where(CheckIn.goal_id == goal_id)
        .order_by(CheckIn.date.desc(), CheckIn.created_at.desc()).limit(100)))
    roadmaps = list(db.scalars(select(Roadmap).where(Roadmap.goal_id == goal_id)
        .order_by(Roadmap.created_at.desc())))
    rows = db.scalars(select(GoalActivity.activity_date).where(GoalActivity.goal_id == goal_id, GoalActivity.category != "goal_failed").distinct()).all()
    failed_days = set(db.scalars(select(GoalActivity.activity_date).where(GoalActivity.goal_id == goal_id, GoalActivity.category == "goal_failed").distinct()).all())
    active_days = {date.fromisoformat(value) for value in rows}
    anchor = date.today() if date.today() in active_days else date.today() - timedelta(days=1)
    streak = 0
    while anchor - timedelta(days=streak) in active_days:
        streak += 1
    longest_streak, running_streak, previous_day = 0, 0, None
    for activity_day in sorted(active_days):
        running_streak = running_streak + 1 if previous_day and activity_day == previous_day + timedelta(days=1) else 1
        longest_streak = max(longest_streak, running_streak)
        previous_day = activity_day
    tracking_start = goal.created_at.date() if goal.created_at else date.today()
    tracking_days = max((date.today() - tracking_start).days + 1, 1)
    history_start = max(tracking_start, date.today() - timedelta(days=27))
    daily_history = [
        {"date": (history_start + timedelta(days=offset)).isoformat(), "recorded": (history_start + timedelta(days=offset)) in active_days, "status": "completed" if (history_start + timedelta(days=offset)) in active_days else "failed" if (history_start + timedelta(days=offset)).isoformat() in failed_days else "missed"}
        for offset in range((date.today() - history_start).days + 1)
    ]
    return {
        "goal": GoalRead.model_validate(goal).model_dump(),
        "current_streak": streak, "longest_streak": longest_streak,
        "activity_days": len(active_days), "tracking_days": tracking_days,
        "missed_days": max(tracking_days - len(active_days), 0),
        "daily_history": daily_history,
        "activities": [GoalActivityRead.model_validate(x).model_dump() for x in activities],
        "checkins": [CheckInRead.model_validate(x).model_dump() for x in checkins],
        "roadmaps": [{"id": r.id, "title": r.title, "status": roadmap_status(db, r)} for r in roadmaps],
    }


@router.post("/plans", response_model=PlanRead)
def create_plan(payload: PlanCreate, db: Session = Depends(get_db)):
    obj = Plan(**payload.model_dump()); db.add(obj); db.commit(); db.refresh(obj); return obj


@router.get("/plans", response_model=list[PlanRead])
def list_plans(db: Session = Depends(get_db)):
    return db.scalars(select(Plan).order_by(Plan.planned_start)).all()


@router.patch("/plans/{plan_id}", response_model=PlanRead)
def update_plan(plan_id: str, payload: PlanUpdate, db: Session = Depends(get_db)):
    obj = db.get(Plan, plan_id)
    if not obj:
        raise HTTPException(404, "Plan not found")
    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(obj, key, value)
    db.commit(); db.refresh(obj)
    return obj


@router.delete("/plans/{plan_id}")
def delete_plan(plan_id: str, db: Session = Depends(get_db)):
    obj = db.get(Plan, plan_id)
    if not obj:
        raise HTTPException(404, "Plan not found")
    db.delete(obj); db.commit()
    return {"deleted": True, "id": plan_id}


@router.get("/timeline/{day}")
def get_timeline(day: date, db: Session = Depends(get_db)):
    return {"date": day.isoformat(), "items": timeline(db, day)}


@router.get("/analytics/daily/{day}")
def get_daily_summary(day: date, db: Session = Depends(get_db)):
    return daily_summary(db, day)


@router.get("/analytics/planned-vs-actual")
def get_planned_vs_actual(start: date, end: date, db: Session = Depends(get_db)):
    if end < start: raise HTTPException(400, "end must be on or after start")
    return planned_vs_actual(db, start, end)


@router.get("/analytics/study-dashboard")
def get_study_dashboard(days: int = Query(default=28, ge=7, le=365), db: Session = Depends(get_db)):
    return study_dashboard(db, days)


@router.post("/notes", response_model=NoteRead)
def create_note(payload: NoteCreate, db: Session = Depends(get_db)):
    obj = Note(**payload.model_dump()); db.add(obj); db.commit(); db.refresh(obj); return obj


@router.patch("/notes/{note_id}", response_model=NoteRead)
def update_note(note_id: str, payload: NoteUpdate, db: Session = Depends(get_db)):
    obj = db.get(Note, note_id)
    if not obj: raise HTTPException(404, "Note not found")
    for key, value in payload.model_dump(exclude_unset=True).items(): setattr(obj, key, value)
    db.commit(); db.refresh(obj); audit_record(db, "update", "note", note_id); db.commit(); return obj

@router.delete("/notes/{note_id}")
def delete_note(note_id: str, db: Session = Depends(get_db)):
    obj = db.get(Note, note_id)
    if not obj: raise HTTPException(404, "Note not found")
    db.delete(obj); db.commit(); audit_record(db, "delete", "note", note_id); db.commit(); return {"deleted": True, "id": note_id}

@router.get("/notes", response_model=list[NoteRead])
def list_notes(db: Session = Depends(get_db)):
    return db.scalars(select(Note).order_by(Note.updated_at.desc())).all()


@router.post("/expenses", response_model=ExpenseRead)
def create_expense(payload: ExpenseCreate, db: Session = Depends(get_db)):
    obj = Expense(**payload.model_dump())
    db.add(obj); db.commit(); db.refresh(obj)
    return obj


@router.get("/expenses", response_model=list[ExpenseRead])
def list_expenses(db: Session = Depends(get_db), limit: int = Query(100, ge=1, le=500)):
    return db.scalars(select(Expense).order_by(Expense.spent_at.desc()).limit(limit)).all()


@router.post("/medicine", response_model=MedicineRead)
def create_medicine(payload: MedicineCreate, db: Session = Depends(get_db)):
    data = payload.model_dump()
    if data["taken_at"] is None and data["status"] == "taken": data["taken_at"] = datetime.now(timezone.utc)
    obj = MedicineRecord(**data); db.add(obj); db.commit(); db.refresh(obj); return obj


@router.get("/medicine", response_model=list[MedicineRead])
def list_medicine(db: Session = Depends(get_db)):
    return db.scalars(select(MedicineRecord).order_by(MedicineRecord.taken_at.desc())).all()


@router.patch("/medicine/{medicine_id}", response_model=MedicineRead)
def update_medicine(medicine_id: str, payload: MedicineUpdate, db: Session = Depends(get_db)):
    medicine = db.get(MedicineRecord, medicine_id)
    if not medicine:
        raise HTTPException(404, "Medicine record not found")
    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(medicine, key, value)
    db.commit(); db.refresh(medicine)
    return medicine


@router.delete("/medicine/{medicine_id}")
def delete_medicine(medicine_id: str, db: Session = Depends(get_db)):
    medicine = db.get(MedicineRecord, medicine_id)
    if not medicine:
        raise HTTPException(404, "Medicine record not found")
    db.delete(medicine)
    db.commit()
    return {"deleted": True, "id": medicine_id}


@router.post("/habits", response_model=HabitRead)
def create_habit(payload: HabitCreate, db: Session = Depends(get_db)):
    obj = Habit(**payload.model_dump()); db.add(obj); db.commit(); db.refresh(obj); return obj


@router.get("/habits", response_model=list[HabitRead])
def list_habits(db: Session = Depends(get_db)):
    return db.scalars(select(Habit).order_by(Habit.active.desc(), Habit.name)).all()


@router.patch("/habits/{habit_id}", response_model=HabitRead)
def update_habit(habit_id: str, payload: HabitUpdate, db: Session = Depends(get_db)):
    obj = db.get(Habit, habit_id)
    if not obj:
        raise HTTPException(404, "Habit not found")
    for key, value in payload.model_dump(exclude_unset=True).items():
        setattr(obj, key, value)
    db.commit()
    db.refresh(obj)
    return obj


@router.delete("/habits/{habit_id}")
def delete_habit(habit_id: str, db: Session = Depends(get_db)):
    obj = db.get(Habit, habit_id)
    if not obj:
        raise HTTPException(404, "Habit not found")
    db.execute(delete(HabitLog).where(HabitLog.habit_id == habit_id))
    db.delete(obj)
    db.commit()
    return {"deleted": True, "id": habit_id}


@router.post("/health", response_model=HealthLogRead)
def create_health_log(payload: HealthLogCreate, db: Session = Depends(get_db)):
    obj = HealthLog(**payload.model_dump()); db.add(obj); db.commit(); db.refresh(obj); return obj


@router.get("/health-logs", response_model=list[HealthLogRead])
def list_health_logs(db: Session = Depends(get_db)):
    return db.scalars(select(HealthLog).order_by(HealthLog.logged_at.desc())).all()


@router.delete("/health-logs/{health_log_id}")
def delete_health_log(health_log_id: str, db: Session = Depends(get_db)):
    health_log = db.get(HealthLog, health_log_id)
    if not health_log:
        raise HTTPException(404, "Health log not found")
    db.delete(health_log)
    db.commit()
    return {"deleted": True, "id": health_log_id}


@router.post("/study", response_model=StudySessionRead)
def create_study_session(payload: StudySessionCreate, db: Session = Depends(get_db)):
    linked_task = db.get(Task, payload.task_id) if payload.task_id else None
    if payload.task_id and not linked_task:
        raise HTTPException(404, "Task not found")
    if payload.goal_id and not db.get(Goal, payload.goal_id):
        raise HTTPException(404, "Goal not found")
    if payload.roadmap_item_id and not db.get(RoadmapItem, payload.roadmap_item_id):
        raise HTTPException(404, "Roadmap item not found")
    obj = StudySession(**payload.model_dump())
    if linked_task:
        linked_task.actual_minutes += payload.duration_minutes
    db.add(obj)
    db.flush()
    started_at = payload.started_at
    if started_at.tzinfo is None:
        started_at = started_at.replace(tzinfo=timezone.utc)
    db.add(Event(
        title=f"Focus session: {payload.subject}",
        category="study",
        start_at=started_at,
        duration_minutes=payload.duration_minutes,
        status="logged",
        notes=payload.notes,
    ))
    db.commit()
    db.refresh(obj)
    return obj


@router.get("/study", response_model=list[StudySessionRead])
def list_study_sessions(db: Session = Depends(get_db)):
    return db.scalars(select(StudySession).order_by(StudySession.started_at.desc())).all()


@router.post("/distractions", response_model=DistractionLogRead)
def create_distraction(payload: DistractionLogCreate, db: Session = Depends(get_db)):
    values = payload.model_dump()
    values["app_name"] = payload.app_name.strip()
    if values.get("duration_seconds") is None:
        values["duration_seconds"] = values["duration_minutes"] * 60
    obj = DistractionLog(**values)
    db.add(obj); db.commit(); db.refresh(obj)
    return obj


@router.get("/distractions", response_model=list[DistractionLogRead])
def list_distractions(db: Session = Depends(get_db), limit: int = Query(200, ge=1, le=1000)):
    return db.scalars(select(DistractionLog).order_by(DistractionLog.started_at.desc()).limit(limit)).all()


@router.delete("/distractions")
def clear_distractions(db: Session = Depends(get_db)):
    count = db.scalar(select(func.count()).select_from(DistractionLog)) or 0
    db.execute(delete(DistractionLog))
    db.commit()
    return {"deleted": count}


@router.put("/browser-activity/profiles/{profile_id}")
def register_browser_profile(profile_id: str, payload: BrowserProfileUpsert, db: Session = Depends(get_db)):
    if profile_id != payload.id:
        raise HTTPException(422, "Profile ID does not match the request path")
    profile = db.get(BrowserProfile, profile_id)
    token = secrets.token_urlsafe(32)
    token_hash = sha256(token.encode("utf-8")).hexdigest()
    profile_seen_at = datetime.now(timezone.utc)
    if profile:
        profile.browser, profile.label, profile.active = payload.browser, payload.label.strip(), True
        profile.access_token_hash = token_hash
        profile.last_seen_at = profile_seen_at
    else:
        profile = BrowserProfile(id=profile_id, browser=payload.browser, label=payload.label.strip(), active=True, access_token_hash=token_hash, last_seen_at=profile_seen_at)
        db.add(profile)
    db.commit()
    return {"id": profile.id, "browser": profile.browser, "label": profile.label, "active": profile.active, "browser_token": token}


@router.get("/browser-activity/profiles")
def list_browser_profiles(db: Session = Depends(get_db)):
    now = datetime.now(timezone.utc)
    return [{"id": p.id, "browser": p.browser, "label": p.label, "active": p.active,
             "last_seen_at": p.last_seen_at,
             "connected": bool(p.last_seen_at and (now - (p.last_seen_at.replace(tzinfo=timezone.utc) if p.last_seen_at.tzinfo is None else p.last_seen_at)) <= timedelta(minutes=3))}
            for p in db.scalars(select(BrowserProfile).where(BrowserProfile.active.is_(True)).order_by(BrowserProfile.browser, BrowserProfile.label))]


@browser_router.get("/browser-activity/tracking-enabled")
def browser_tracking_enabled(profile: BrowserProfile = Depends(require_browser_token), db: Session = Depends(get_db)):
    control = db.get(BrowserTrackingControl, "global")
    return {"enabled": control.enabled if control else True, "profile_id": profile.id}


@router.get("/browser-activity/control")
def get_browser_tracking_control(db: Session = Depends(get_db)):
    control = db.get(BrowserTrackingControl, "global")
    if not control:
        control = BrowserTrackingControl(id="global", enabled=True)
        db.add(control); db.commit()
    return {"enabled": control.enabled}


@router.put("/browser-activity/control")
def set_browser_tracking_control(payload: BrowserTrackingControlUpdate, db: Session = Depends(get_db)):
    control = db.get(BrowserTrackingControl, "global")
    if not control:
        control = BrowserTrackingControl(id="global", enabled=payload.enabled)
        db.add(control)
    else:
        control.enabled = payload.enabled
    db.commit()
    return {"enabled": control.enabled}


@browser_router.post("/browser-activity/profiles/{profile_id}/heartbeat")
def browser_profile_heartbeat(profile_id: str, profile: BrowserProfile = Depends(require_browser_token), db: Session = Depends(get_db)):
    if profile_id != profile.id:
        raise HTTPException(403, "This token belongs to a different browser profile")
    profile.last_seen_at = datetime.now(timezone.utc)
    db.commit()
    return {"ok": True}


@browser_router.post("/browser-activity/segments")
def save_browser_activity(payload: BrowserActivityBatch, profile: BrowserProfile = Depends(require_browser_token), db: Session = Depends(get_db)):
    if not payload.segments:
        return {"saved": 0}
    profile_ids = {s.profile_id for s in payload.segments}
    if profile_ids != {profile.id}:
        raise HTTPException(403, "This token can only submit activity for its registered profile")
    existing = set(db.scalars(select(BrowserActivity.id).where(BrowserActivity.id.in_([s.id for s in payload.segments]))))
    rows = []
    for segment in payload.segments:
        if segment.id in existing:
            continue
        started_at = segment.started_at
        cutoff = profile.clear_before
        if started_at.tzinfo is None:
            started_at = started_at.replace(tzinfo=timezone.utc)
        if cutoff and cutoff.tzinfo is None:
            cutoff = cutoff.replace(tzinfo=timezone.utc)
        if cutoff and started_at <= cutoff:
            continue
        values = segment.model_dump()
        values["domain"] = segment.domain.lower().strip().removeprefix("www.")
        rows.append(BrowserActivity(**values))
    db.add_all(rows)
    db.commit()
    return {"saved": len(rows)}


@router.get("/browser-activity/summary")
def browser_activity_summary(
    start: date = Query(), end: date = Query(),
    browser: str | None = Query(default=None, pattern="^(chrome|edge|brave)$"),
    profile_id: str | None = Query(default=None, max_length=36),
    timezone_offset_minutes: int = Query(default=0, ge=-840, le=840),
    db: Session = Depends(get_db),
):
    if end < start or (end - start).days > 366:
        raise HTTPException(422, "Choose a date range of up to 367 days")
    start_at = datetime.combine(start, datetime.min.time(), tzinfo=timezone.utc) - timedelta(minutes=timezone_offset_minutes)
    end_at = datetime.combine(end + timedelta(days=1), datetime.min.time(), tzinfo=timezone.utc) - timedelta(minutes=timezone_offset_minutes)
    query = (select(BrowserActivity, BrowserProfile)
             .join(BrowserProfile, BrowserActivity.profile_id == BrowserProfile.id)
             .where(BrowserActivity.started_at >= start_at, BrowserActivity.started_at < end_at))
    if browser: query = query.where(BrowserProfile.browser == browser)
    if profile_id: query = query.where(BrowserProfile.id == profile_id)
    rows = db.execute(query).all()
    domains: dict[str, int] = {}
    browsers: dict[str, int] = {}
    profiles: dict[str, dict] = {}
    total = 0
    for activity, profile in rows:
        seconds = activity.duration_seconds
        total += seconds
        domains[activity.domain] = domains.get(activity.domain, 0) + seconds
        browsers[profile.browser] = browsers.get(profile.browser, 0) + seconds
        key = profile.id
        item = profiles.setdefault(key, {"id": key, "browser": profile.browser, "label": profile.label, "seconds": 0})
        item["seconds"] += seconds
    return {
        "start": start.isoformat(), "end": end.isoformat(), "total_seconds": total,
        "available_profiles": [{"id": p.id, "browser": p.browser, "label": p.label}
                               for p in db.scalars(select(BrowserProfile).where(BrowserProfile.active.is_(True)).order_by(BrowserProfile.browser, BrowserProfile.label))],
        "by_browser": [{"browser": k, "seconds": v} for k, v in sorted(browsers.items(), key=lambda x: -x[1])],
        "by_profile": sorted(profiles.values(), key=lambda x: -x["seconds"]),
        "by_domain": [{"domain": k, "seconds": v} for k, v in sorted(domains.items(), key=lambda x: -x[1])[:100]],
    }


@router.get("/activity/summary")
def unified_activity_summary(
    start: date = Query(), end: date = Query(),
    browser: str | None = Query(default=None, pattern="^(chrome|edge|brave)$"),
    profile_id: str | None = Query(default=None, max_length=36),
    category: str | None = Query(default=None, max_length=40),
    timezone_offset_minutes: int = Query(default=0, ge=-840, le=840),
    db: Session = Depends(get_db),
):
    if end < start or (end - start).days > 366:
        raise HTTPException(422, "Choose a date range of up to 367 days")
    offset = timedelta(minutes=timezone_offset_minutes)
    start_at = datetime.combine(start, datetime.min.time(), tzinfo=timezone.utc) - offset
    end_at = datetime.combine(end + timedelta(days=1), datetime.min.time(), tzinfo=timezone.utc) - offset
    days = {
        (start + timedelta(days=i)).isoformat(): {"date": (start + timedelta(days=i)).isoformat(), "applications": 0, "websites": 0}
        for i in range((end - start).days + 1)
    }
    hours = [{"hour": hour, "applications": 0, "websites": 0} for hour in range(24)]
    applications: dict[str, dict] = {}
    browsers: dict[str, int] = {}
    profiles: dict[str, dict] = {}
    domains: dict[str, int] = {}
    categories: dict[str, int] = {}
    domain_categories: dict[tuple[str, str], int] = {}
    application_seconds = website_seconds = 0
    browser_apps = {"chrome.exe", "msedge.exe", "brave.exe", "firefox.exe", "vivaldi.exe", "opera.exe"}

    def add_period(kind: str, started_at: datetime, seconds: int) -> None:
        value = started_at.replace(tzinfo=timezone.utc) if started_at.tzinfo is None else started_at.astimezone(timezone.utc)
        local = value + offset
        day_key = local.date().isoformat()
        if day_key not in days:
            return
        days[day_key][kind] += seconds
        hours[local.hour][kind] += seconds

    app_rows = db.scalars(select(DistractionLog).where(
        DistractionLog.started_at >= start_at,
        DistractionLog.started_at < end_at,
    )).all()
    category_overrides = {
        (item.kind, item.value): item.category
        for item in db.scalars(select(ActivityCategoryOverride)).all()
    }
    for row in app_rows:
        app_name = row.app_name.strip() or "Other app"
        if app_name.lower() in browser_apps:
            continue
        seconds = max(row.duration_seconds if row.duration_seconds is not None else row.duration_minutes * 60, 0)
        override = category_overrides.get(("app", app_name.lower()))
        app_category = override or classify_app(app_name, row.notes or "", row.category)
        if category and category.lower() != app_category.lower():
            continue
        application_seconds += seconds
        add_period("applications", row.started_at, seconds)
        item = applications.setdefault((app_name, app_category), {"app": app_name, "category": app_category, "seconds": 0})
        item["seconds"] += seconds
        categories[app_category] = categories.get(app_category, 0) + seconds

    query = (select(BrowserActivity, BrowserProfile)
             .join(BrowserProfile, BrowserActivity.profile_id == BrowserProfile.id)
             .where(BrowserActivity.started_at >= start_at, BrowserActivity.started_at < end_at))
    if browser:
        query = query.where(BrowserProfile.browser == browser)
    if profile_id:
        query = query.where(BrowserProfile.id == profile_id)
    for activity, profile in db.execute(query).all():
        seconds = max(activity.duration_seconds, 0)
        override = category_overrides.get(("domain", activity.domain.lower()))
        site_category = override or classify_domain(activity.domain, profile.label)
        if category and category.lower() != site_category.lower():
            continue
        website_seconds += seconds
        add_period("websites", activity.started_at, seconds)
        domains[activity.domain] = domains.get(activity.domain, 0) + seconds
        domain_categories[(activity.domain, site_category)] = domain_categories.get((activity.domain, site_category), 0) + seconds
        categories[site_category] = categories.get(site_category, 0) + seconds
        browsers[profile.browser] = browsers.get(profile.browser, 0) + seconds
        item = profiles.setdefault(profile.id, {"id": profile.id, "browser": profile.browser, "label": profile.label, "seconds": 0})
        item["seconds"] += seconds

    now = datetime.now(timezone.utc)
    available_profiles = []
    for profile in db.scalars(select(BrowserProfile).where(BrowserProfile.active.is_(True)).order_by(BrowserProfile.browser, BrowserProfile.label)):
        last_seen = profile.last_seen_at
        if last_seen and last_seen.tzinfo is None:
            last_seen = last_seen.replace(tzinfo=timezone.utc)
        available_profiles.append({"id": profile.id, "browser": profile.browser, "label": profile.label,
                                   "last_seen_at": profile.last_seen_at,
                                   "connected": bool(last_seen and now - last_seen <= timedelta(minutes=3))})
    control = db.get(BrowserTrackingControl, "global")
    return {
        "start": start.isoformat(), "end": end.isoformat(),
        "total_seconds": application_seconds + website_seconds,
        "application_seconds": application_seconds, "website_seconds": website_seconds,
        "browser_tracking_enabled": control.enabled if control else True,
        "by_day": list(days.values()), "by_hour": hours,
        "applications": sorted(applications.values(), key=lambda x: -x["seconds"])[:50],
        "by_category": [{"category": k, "seconds": v} for k, v in sorted(categories.items(), key=lambda x: -x[1])],
        "by_browser": [{"browser": k, "seconds": v} for k, v in sorted(browsers.items(), key=lambda x: -x[1])],
        "by_profile": sorted(profiles.values(), key=lambda x: -x["seconds"]),
        "by_domain": [{"domain": k, "seconds": v} for k, v in sorted(domains.items(), key=lambda x: -x[1])[:100]],
        "by_domain_category": [{"domain": k[0], "category": k[1], "seconds": v} for k, v in sorted(domain_categories.items(), key=lambda x: -x[1])[:100]],
        "available_profiles": available_profiles,
    }


@router.get("/activity/categories")
def get_activity_categories(db: Session = Depends(get_db)):
    return {"categories": CATEGORIES, "overrides": [{"kind": x.kind, "value": x.value, "category": x.category} for x in db.scalars(select(ActivityCategoryOverride))]}


@router.put("/activity/categories")
def set_activity_category(payload: dict, db: Session = Depends(get_db)):
    kind, value, category = payload.get("kind"), str(payload.get("value", "")).strip(), payload.get("category")
    if kind not in ("domain", "app") or not value or category not in CATEGORIES:
        raise HTTPException(422, "Choose a valid activity, category, and value")
    value = value.lower()
    row = db.scalar(select(ActivityCategoryOverride).where(ActivityCategoryOverride.kind == kind, ActivityCategoryOverride.value == value))
    if row is None:
        row = ActivityCategoryOverride(kind=kind, value=value, category=category)
        db.add(row)
    else:
        row.category = category
    db.commit()
    return {"kind": kind, "value": value, "category": category}


@router.delete("/activity/categories")
def reset_activity_category(kind: str = Query(), value: str = Query(), db: Session = Depends(get_db)):
    db.execute(delete(ActivityCategoryOverride).where(ActivityCategoryOverride.kind == kind, ActivityCategoryOverride.value == value.lower()))
    db.commit()
    return {"reset": True}


@router.delete("/browser-activity")
def clear_browser_activity(db: Session = Depends(get_db)):
    count = db.scalar(select(func.count()).select_from(BrowserActivity)) or 0
    db.execute(delete(BrowserActivity))
    cleared_at = datetime.now(timezone.utc)
    for profile in db.scalars(select(BrowserProfile)):
        profile.clear_before = cleared_at
    db.commit()
    return {"deleted": count}


@router.delete("/distractions/{distraction_id}")
def delete_distraction(distraction_id: str, db: Session = Depends(get_db)):
    obj = db.get(DistractionLog, distraction_id)
    if not obj: raise HTTPException(404, "Distraction log not found")
    db.delete(obj); db.commit()
    return {"deleted": True, "id": distraction_id}


@router.post("/reading", response_model=ReadingSessionRead)
def create_reading_session(payload: ReadingSessionCreate, db: Session = Depends(get_db)):
    obj = ReadingSession(**payload.model_dump()); db.add(obj); db.commit(); db.refresh(obj); return obj


@router.get("/reading", response_model=list[ReadingSessionRead])
def list_reading_sessions(db: Session = Depends(get_db)):
    return db.scalars(select(ReadingSession).order_by(ReadingSession.started_at.desc())).all()


@router.post("/projects", response_model=ProjectRead)
def create_project(payload: ProjectCreate, db: Session = Depends(get_db)):
    obj = Project(**payload.model_dump()); db.add(obj); db.commit(); db.refresh(obj); return obj


@router.patch("/projects/{project_id}", response_model=ProjectRead)
def update_project(project_id: str, payload: ProjectUpdate, db: Session = Depends(get_db)):
    obj = db.get(Project, project_id)
    if not obj: raise HTTPException(404, "Project not found")
    for key, value in payload.model_dump(exclude_unset=True).items(): setattr(obj, key, value)
    db.commit(); db.refresh(obj); audit_record(db, "update", "project", project_id); db.commit(); return obj

@router.delete("/projects/{project_id}")
def delete_project(project_id: str, db: Session = Depends(get_db)):
    obj = db.get(Project, project_id)
    if not obj: raise HTTPException(404, "Project not found")
    obj.status = "archived"; db.commit(); audit_record(db, "archive", "project", project_id); db.commit(); return {"deleted": True, "id": project_id}

@router.get("/projects", response_model=list[ProjectRead])
def list_projects(db: Session = Depends(get_db)):
    return db.scalars(select(Project).order_by(Project.updated_at.desc())).all()


@router.post("/reflections", response_model=ReflectionRead)
def create_reflection(payload: ReflectionCreate, db: Session = Depends(get_db)):
    existing = db.scalar(select(DailyReflection).where(DailyReflection.date_key == payload.date_key))
    if existing:
        for key, value in payload.model_dump().items(): setattr(existing, key, value)
        db.commit(); db.refresh(existing); return existing
    obj = DailyReflection(**payload.model_dump()); db.add(obj); db.commit(); db.refresh(obj); return obj


@router.get("/reflections", response_model=list[ReflectionRead])
def list_reflections(db: Session = Depends(get_db)):
    return db.scalars(select(DailyReflection).order_by(DailyReflection.date_key.desc())).all()


@router.post("/sync/push")
def sync_push(payload: SyncBatch, db: Session = Depends(get_db)):
    return apply_batch(db, payload.device_id, [record.model_dump() for record in payload.records])


@router.get("/sync/pull")
def sync_pull(
    device_id: str,
    after: datetime | None = None,
    after_id: str | None = None,
    limit: int = Query(default=500, ge=1, le=500),
    db: Session = Depends(get_db),
):
    stmt = select(SyncRecord).where(SyncRecord.device_id != device_id)
    if after is not None:
        if after_id is not None:
            stmt = stmt.where(
                or_(
                    SyncRecord.created_at > after,
                    (SyncRecord.created_at == after) & (SyncRecord.id > after_id),
                )
            )
        else:
            stmt = stmt.where(SyncRecord.created_at > after)
    rows = db.scalars(
        stmt.order_by(SyncRecord.created_at, SyncRecord.id).limit(limit)
    ).all()
    return {
        "records": [
            {"record_id": r.record_id, "operation": r.operation, "version": r.version, "encrypted_payload": r.encrypted_payload, "created_at": r.created_at}
            for r in rows
        ],
        "next_after": rows[-1].created_at if rows else after,
        "next_after_id": rows[-1].id if rows else after_id,
        "has_more": len(rows) == limit,
    }


@router.post("/sync/ack")
def sync_ack(device_id: str, record_ids: list[str], db: Session = Depends(get_db)):
    rows = db.scalars(select(SyncRecord).where(SyncRecord.record_id.in_(record_ids))).all()
    now = datetime.now(timezone.utc)
    count = 0
    for row in rows:
        if row.acked_at is None:
            row.acked_at = now; count += 1
    db.commit()
    return {"acknowledged": count, "device_id": device_id}

@router.post("/ai/plan-tomorrow", response_model=AIResponse)
async def ai_plan_tomorrow(payload: AIQuery, db: Session = Depends(get_db)):
    service = OllamaService()
    context = service.build_context(db, datetime.now(timezone.utc).date(), payload.max_records)
    try:
        answer = await service.plan_tomorrow(context)
    except Exception as exc:
        raise HTTPException(503, f"Local AI unavailable: {exc}") from exc
    return AIResponse(answer=answer, model=service.model, context_records=payload.max_records)

@router.post("/ai/ask", response_model=AIResponse)
async def ai_ask(payload: AIQuery, db: Session = Depends(get_db)):
    service = OllamaService()
    context = service.build_context(db, datetime.now(timezone.utc).date(), payload.max_records)
    try:
        answer = await service.ask(payload.question, context)
    except Exception as exc:
        raise HTTPException(503, f"Local AI unavailable: {exc}") from exc
    return AIResponse(answer=answer, model=service.model, context_records=payload.max_records)


@router.post("/ai/orchestrate", response_model=AIOrchestrateResponse)
async def ai_orchestrate(payload: AIOrchestrateRequest, db: Session = Depends(get_db)):
    """Grounded assistant conversation backed by bounded application tools."""
    try:
        return await PersonalAssistantOrchestrator(db).respond(
            payload.message,
            payload.session_id,
            payload.local_date,
            payload.local_time,
            payload.page_context,
        )
    except Exception as exc:
        raise HTTPException(503, f"Local AI unavailable: {exc}") from exc


@router.post("/ai/chat", response_model=AIChatResponse)
async def ai_chat(payload: AIChatRequest, db: Session = Depends(get_db)):
    """Read-only accountability conversation. Suggested actions are never applied here."""
    today = date.today()
    facts = today_progress(db, today)
    context = OllamaService().build_context(db, today, 30)
    context += f"\nDETERMINISTIC ROADMAP FACTS (do not recalculate): {facts}"
    prompt = (
        "You are a concise accountability assistant. Use supplied facts only. "
        "Do not invent progress, modify plans, or promise changes. Explain one useful next action.\n"
        f"User message: {payload.message}"
    )
    service = OllamaService()
    try:
        message = await service.ask(prompt, context)
    except Exception as exc:
        raise HTTPException(503, f"Local AI unavailable: {exc}") from exc
    attention = facts["attention"]
    observation = {"type": attention[0]["status"], "entity_id": attention[0]["roadmap_id"]} if attention else {"type": "ON_TRACK" if facts["today_targets"] else "INFO"}
    db.add(AIInteraction(type=payload.context_type, user_message=payload.message, ai_response=message))
    db.commit()
    return AIChatResponse(message=message, observation=observation, suggested_actions=[], requires_confirmation=True)


@router.post("/ai/check-in", response_model=AIChatResponse)
async def ai_checkin(payload: AIChatRequest, db: Session = Depends(get_db)):
    return await ai_chat(payload.model_copy(update={"context_type": "check_in"}), db)


@router.post("/ai/weekly-review", response_model=AIChatResponse)
async def ai_weekly_review(payload: AIChatRequest, db: Session = Depends(get_db)):
    return await ai_chat(payload.model_copy(update={"context_type": "weekly_review"}), db)


@router.post("/ai/interpret", response_model=AIActionResponse)
async def ai_interpret(payload: AIActionQuery, db: Session = Depends(get_db)):
    service = OllamaService()
    context = service.build_interpret_context(db)
    try:
        action = await service.interpret(payload.question, context, payload.local_date, payload.local_time)
    except Exception as exc:
        raise HTTPException(503, f"Local AI unavailable: {exc}") from exc
    return {**action, "model": service.model, "context_records": int(bool(context))}


def _action_datetime(item, local_date: str, default_time: str) -> datetime:
    raw_datetime = getattr(item, "occurred_at", None)
    if raw_datetime:
        value = datetime.fromisoformat(raw_datetime)
    else:
        value = datetime.fromisoformat(f"{item.date or local_date}T{item.time or default_time}")
    if value.tzinfo is None:
        value = value.astimezone()
    return value.astimezone(timezone.utc)


def _add_ai_timeline_event(db: Session, *, title: str, category: str, started_at: datetime, duration_minutes: int | None = None, notes: str | None = None) -> Event:
    event = Event(
        title=title[:200],
        category=category,
        start_at=started_at,
        duration_minutes=duration_minutes,
        status="logged",
        notes=notes,
    )
    db.add(event)
    return event


def _apply_ai_mutation(db: Session, item) -> dict:
    supported = {
        "task": (Task, Task.title, TaskUpdate, {"title", "description", "due_at", "status", "priority", "planned_minutes"}),
        "goal": (Goal, Goal.title, GoalUpdate, {"title", "period", "target_date", "description", "status"}),
        "note": (Note, Note.title, NoteUpdate, {"title", "body"}),
        "event": (Event, Event.title, EventUpdate, {"title", "category", "start_at", "duration_minutes", "status", "notes"}),
        "roadmap_item": (RoadmapItem, RoadmapItem.title, RoadmapItemUpdate, {"title", "planned_date", "status", "progress"}),
    }
    if item.intent not in supported:
        raise HTTPException(422, f"AI cannot {item.operation} '{item.intent}' records")
    if not item.target_title or not item.target_title.strip():
        raise HTTPException(422, "An exact existing record title is required")

    model, title_column, update_schema, allowed_fields = supported[item.intent]
    query = select(model)
    if item.intent == "event":
        query = query.where(Event.deleted.is_(False))
    normalized_target = item.target_title.strip().casefold()
    matches = [
        record
        for record in db.scalars(query).all()
        if getattr(record, title_column.key).strip().casefold() == normalized_target
    ]
    if len(matches) != 1:
        if not matches:
            raise HTTPException(422, f"No {item.intent} titled '{item.target_title}' exists")
        raise HTTPException(422, f"More than one {item.intent} is titled '{item.target_title}'; use a unique title")
    obj = matches[0]
    existing_title = getattr(obj, title_column.key)

    if item.operation == "delete":
        if item.intent == "event":
            obj.deleted = True
        else:
            if item.intent == "goal" and db.scalar(select(Goal.id).where(Goal.parent_goal_id == obj.id).limit(1)):
                raise HTTPException(409, "Move or delete child goals first")
            db.delete(obj)
        _add_ai_timeline_event(
            db,
            title=f"Deleted {item.intent}: {existing_title}",
            category=item.intent,
            started_at=datetime.now(timezone.utc),
            notes="Record deleted through AI Space.",
        )
        return {"intent": item.intent, "operation": "delete", "id": obj.id, "title": existing_title}

    changes = item.changes
    if not changes:
        raise HTTPException(422, "An update must include at least one changed field")
    unknown = set(changes) - allowed_fields
    if unknown:
        raise HTTPException(422, f"Unsupported {item.intent} fields: {', '.join(sorted(unknown))}")
    try:
        validated = update_schema.model_validate(changes).model_dump(exclude_unset=True)
    except ValidationError as exc:
        raise HTTPException(422, f"Invalid {item.intent} update: {exc}") from exc
    if item.intent == "goal" and "period" in validated:
        _validate_goal_parent(validated["period"], obj.parent_goal_id, db)
    was_completed = item.intent == "task" and obj.status == "completed"
    for key, value in validated.items():
        setattr(obj, key, value)
    changed_title = validated.get("title", existing_title)
    completed_now = item.intent == "task" and not was_completed and obj.status == "completed"
    _add_ai_timeline_event(
        db,
        title=f"Completed task: {obj.title}" if completed_now else f"Updated {item.intent}: {changed_title}",
        category=item.intent,
        started_at=datetime.now(timezone.utc),
        notes=(
            "Task completed through AI Space."
            if completed_now
            else f"Changed fields through AI Space: {', '.join(validated)}."
        ),
    )
    return {
        "intent": item.intent,
        "operation": "update",
        "id": obj.id,
        "title": validated.get("title", item.target_title),
        "changes": validated,
    }


@router.post("/ai/apply")
def apply_ai_actions(payload: AIActionApply, db: Session = Depends(get_db)):
    if not payload.confirmed:
        raise HTTPException(409, "AI actions require explicit user confirmation")
    saved = []
    try:
        for item in payload.items:
            intent = item.intent
            title = (item.title or "").strip()
            if item.operation in {"update", "delete"}:
                saved.append(_apply_ai_mutation(db, item))
                continue
            if intent == "goal_activity":
                goal_name = (item.goal_title or item.parent_goal_title or item.target_title or "").strip()
                if not goal_name:
                    raise HTTPException(422, "Goal activity requires a goal title")
                matching_goals = [
                    goal
                    for goal in db.scalars(select(Goal).where(Goal.status == "active")).all()
                    if goal.title.casefold() == goal_name.casefold()
                ]
                if len(matching_goals) != 1:
                    raise HTTPException(422, f"Goal activity needs one exact active goal titled '{goal_name}'")
                goal = matching_goals[0]
                activity = (item.activity or item.notes or title).strip()
                if not activity:
                    raise HTTPException(422, "Goal activity details are required")
                occurred_at = _action_datetime(item, payload.local_date, payload.local_time)
                goal_activity = GoalActivity(
                    goal_id=goal.id,
                    activity=activity,
                    activity_date=(item.date or payload.local_date),
                    occurred_at=occurred_at,
                    duration_minutes=item.duration_minutes or 0,
                    category=item.category if item.category != "personal" else "goal",
                )
                db.add(goal_activity)
                db.flush()
                _add_ai_timeline_event(
                    db,
                    title=f"{goal.title}: {activity}",
                    category=goal_activity.category,
                    started_at=occurred_at,
                    duration_minutes=goal_activity.duration_minutes,
                    notes=activity,
                )
                saved.append({"intent": intent, "id": goal_activity.id, "title": goal.title, "activity": activity})
                continue
            if intent == "task":
                if not title: raise HTTPException(422, "Task title is required")
                due_at = _action_datetime(item, payload.local_date, "23:59") if item.date or item.time else None
                obj = Task(title=title, due_at=due_at, status="pending", priority=item.priority, planned_minutes=item.duration_minutes)
            elif intent == "study_session":
                if not title: raise HTTPException(422, "Study subject is required")
                started_at = _action_datetime(item, payload.local_date, item.time or payload.local_time)
                obj = StudySession(subject=title, started_at=started_at, duration_minutes=item.duration_minutes or 0, notes=item.notes)
                _add_ai_timeline_event(db, title=f"Focus session: {title}", category="study", started_at=started_at, duration_minutes=item.duration_minutes or 0, notes=item.notes)
            elif intent == "task_subtask":
                parent_title = (item.parent_task_title or "").strip().casefold()
                if not title or not parent_title: raise HTTPException(422, "Subtask title and parent task are required")
                open_tasks = db.scalars(select(Task).where(Task.status != "completed")).all()
                parent_task = next((task for task in open_tasks if task.title.casefold() == parent_title), None)
                if not parent_task: raise HTTPException(422, f"No open task named '{item.parent_task_title}' exists")
                obj = TaskSubtask(task_id=parent_task.id, title=title)
            elif intent == "plan":
                if not title: raise HTTPException(422, "Plan title is required")
                obj = Plan(title=title, planned_start=_action_datetime(item, payload.local_date, "09:00"), planned_minutes=item.duration_minutes or 30, category=item.category, status="planned")
            elif intent == "event":
                if not title: raise HTTPException(422, "Event title is required")
                obj = Event(title=title, start_at=_action_datetime(item, payload.local_date, "09:00"), duration_minutes=item.duration_minutes or 30, category=item.category, status="planned")
            elif intent == "expense":
                if not title or item.amount is None: raise HTTPException(422, "Expense title and amount are required")
                obj = Expense(title=title, amount=item.amount, currency=item.currency or "INR", category=item.category, spent_at=_action_datetime(item, payload.local_date, item.time or payload.local_time), notes=item.notes)
            elif intent == "note":
                body = (item.notes or item.summary or "").strip()
                if not title or not body: raise HTTPException(422, "Note title and content are required")
                obj = Note(title=title, body=body)
            elif intent == "goal":
                if not title or not item.period: raise HTTPException(422, "Goal title and period are required")
                parent_id = None
                if item.parent_goal_title:
                    goal_rows = db.scalars(select(Goal)).all()
                    parent_goal = next((goal for goal in goal_rows if goal.title.casefold() == item.parent_goal_title.strip().casefold()), None)
                    if not parent_goal: raise HTTPException(422, f"No goal named '{item.parent_goal_title}' exists")
                    _validate_goal_parent(item.period, parent_goal.id, db)
                    parent_id = parent_goal.id
                obj = Goal(title=title, period=item.period, target_date=item.date, parent_goal_id=parent_id, description=item.notes, status="active")
            elif intent == "medicine_taken":
                medicine_name = (item.medicine_name or title).strip()
                if not medicine_name: raise HTTPException(422, "Medicine name is required")
                obj = MedicineRecord(medicine_name=medicine_name, status="taken", taken_at=datetime.now(timezone.utc), dose=item.unit)
            elif intent == "habit_create":
                habit_name = (item.habit_name or title).strip()
                if not habit_name: raise HTTPException(422, "Habit name is required")
                obj = Habit(name=habit_name, cadence=item.cadence or "daily", active=True)
            elif intent == "habit_checkin":
                habit_name = (item.habit_name or title).strip().casefold()
                habits = db.scalars(select(Habit).where(Habit.active.is_(True))).all()
                habit = next((candidate for candidate in habits if candidate.name.casefold() == habit_name), None)
                if not habit: raise HTTPException(422, f"No active habit named '{item.habit_name or title}' exists")
                obj = HabitLog(habit_id=habit.id, completed_at=datetime.now(timezone.utc), note=item.notes)
            elif intent == "health":
                metric = (item.metric or title).strip()
                if not metric: raise HTTPException(422, "Health metric is required")
                obj = HealthLog(metric=metric, value=item.value, unit=item.unit, notes=item.notes, logged_at=_action_datetime(item, payload.local_date, item.time or payload.local_time))
            elif intent == "distraction":
                app_name = (item.app_name or title).strip()
                if not app_name or not item.duration_minutes: raise HTTPException(422, "Distraction app and duration are required")
                obj = DistractionLog(app_name=app_name, category=item.category if item.category != "personal" else "browsing", started_at=_action_datetime(item, payload.local_date, item.time or payload.local_time), duration_minutes=item.duration_minutes, notes=item.notes)
            elif intent == "reflection":
                date_key = item.date or payload.local_date
                obj = db.scalar(select(DailyReflection).where(DailyReflection.date_key == date_key))
                if obj:
                    obj.summary = item.summary or title or obj.summary
                    obj.wins = item.wins or obj.wins
                    obj.blockers = item.blockers or obj.blockers
                    obj.adjustments = item.adjustments or obj.adjustments
                else:
                    obj = DailyReflection(date_key=date_key, summary=item.summary or title or None, wins=item.wins, blockers=item.blockers, adjustments=item.adjustments)
            else:
                raise HTTPException(422, f"Cannot save '{intent}' as an action")

            db.add(obj)
            db.flush()
            if intent in {"task", "goal"}:
                _add_ai_timeline_event(
                    db,
                    title=f"{'Task' if intent == 'task' else 'Goal'} created: {title}",
                    category=intent,
                    started_at=datetime.now(timezone.utc),
                    notes=f"Created through AI Space ({item.category}).",
                )
            elif intent not in {"event", "plan"}:
                action_time = datetime.now(timezone.utc)
                if getattr(item, "date", None) or getattr(item, "time", None):
                    action_time = _action_datetime(item, payload.local_date, payload.local_time)
                entry_title = title or getattr(obj, "medicine_name", None) or getattr(obj, "metric", None) or getattr(obj, "app_name", None) or getattr(obj, "name", None)
                _add_ai_timeline_event(
                    db,
                    title=f"{intent.replace('_', ' ').title()}: {entry_title or item.notes or item.summary or 'Activity recorded'}",
                    category=item.category if item.category != "personal" else intent.split("_", 1)[0],
                    started_at=action_time,
                    duration_minutes=item.duration_minutes,
                    notes=item.notes or item.summary,
                )
            saved.append({"intent": intent, "id": obj.id, "title": title or getattr(obj, "medicine_name", None) or getattr(obj, "metric", None) or getattr(obj, "app_name", None) or getattr(obj, "name", None)})
        db.commit()
    except Exception:
        db.rollback()
        raise
    return {"saved": len(saved), "items": saved}


# --- Roadmaps and daily accountability ---
@router.post("/roadmaps", response_model=RoadmapRead)
def create_roadmap(payload: RoadmapCreate, db: Session = Depends(get_db)):
    goal = db.get(Goal, payload.goal_id)
    if not goal:
        raise HTTPException(404, "Goal not found")
    roadmap = Roadmap(**payload.model_dump())
    db.add(roadmap); db.commit(); db.refresh(roadmap)
    return roadmap


def _syllabus_topics(source: str) -> list[str]:
    """Keep planning predictable: accept bullets, lines, or a prose paragraph."""
    import re
    chunks = re.split(r"(?:\r?\n|[;•]+|\s+-\s+)", source)
    topics = []
    for chunk in chunks:
        cleaned = re.sub(r"^\s*(?:\d+[.)]|[-*])\s*", "", chunk).strip(" .")
        if cleaned:
            topics.append(cleaned[:200])
    if len(topics) == 1:
        topics = [p.strip(" .") for p in re.split(r"\.(?:\s+|$)|,(?=\s*(?:and |then |followed))", topics[0]) if p.strip(" .")]
    return topics or ["Review the supplied syllabus"]


def _difficulty(topic: str) -> tuple[str, int]:
    text_value = topic.lower()
    hard = ("dynamic programming", "graph", "tree", "recursion", "system design", "advanced", "optimization", "proof", "algorithm")
    medium = ("linked list", "stack", "queue", "sorting", "database", "api", "object oriented", "complexity", "practice")
    if any(word in text_value for word in hard) or len(topic) > 110:
        return "challenging", 3
    if any(word in text_value for word in medium) or len(topic) > 55:
        return "moderate", 2
    return "foundation", 1


@router.post("/roadmaps/generate")
def generate_roadmap(payload: RoadmapGenerateRequest, db: Session = Depends(get_db)):
    """Create daily, editable work from a pasted syllabus and date range.

    The complexity estimate is deliberately visible in each action title so the
    user can adjust it; no opaque model decision is required to use planning.
    """
    if not db.get(Goal, payload.goal_id):
        raise HTTPException(404, "Goal not found")
    start, target = date.fromisoformat(payload.start_date), date.fromisoformat(payload.target_date)
    if target < start:
        raise HTTPException(422, "Target date must be on or after the start date")
    dates = [start + timedelta(days=i) for i in range((target - start).days + 1)
             if (start + timedelta(days=i)).isoweekday() <= payload.study_days_per_week]
    if not dates:
        raise HTTPException(422, "The selected dates contain no study days")
    roadmap = Roadmap(goal_id=payload.goal_id, title=payload.title, start_date=payload.start_date,
        target_date=payload.target_date, pace_type="daily")
    db.add(roadmap); db.flush()
    topics = _syllabus_topics(payload.topics)
    entries: list[tuple[str, str]] = []
    for topic in topics:
        level, days_needed = _difficulty(topic)
        entries.append((f"Learn: {topic} ({level})", topic))
        for day_number in range(2, days_needed + 1):
            entries.append((f"Practice & recap: {topic} — day {day_number} of {days_needed}", topic))
    # Fill a long plan with spaced review days rather than leaving a 3-month
    # roadmap almost empty.  These remain normal items users can edit/delete.
    review_index = 0
    while len(entries) < len(dates):
        topic = topics[review_index % len(topics)]
        entries.append((f"Spaced review & questions: {topic}", topic))
        review_index += 1
    milestone = Milestone(roadmap_id=roadmap.id, title="Daily study plan", order_index=0,
        planned_start=payload.start_date, planned_end=payload.target_date)
    db.add(milestone); db.flush()
    for index, (title, _) in enumerate(entries[:len(dates)]):
        db.add(RoadmapItem(milestone_id=milestone.id, title=title, order_index=index,
            planned_date=dates[index].isoformat()))
    db.commit(); db.refresh(roadmap)
    return {"roadmap": RoadmapRead.model_validate(roadmap).model_dump(), "days_created": min(len(entries), len(dates)),
            "topics_detected": len(topics), "message": "Your daily plan is ready. Every day can be edited."}


@router.get("/roadmaps", response_model=list[RoadmapRead])
def list_roadmaps(goal_id: str | None = None, db: Session = Depends(get_db)):
    query = select(Roadmap).order_by(Roadmap.created_at.desc())
    if goal_id:
        query = query.where(Roadmap.goal_id == goal_id)
    return db.scalars(query).all()


@router.get("/roadmaps/{roadmap_id}")
def get_roadmap(roadmap_id: str, db: Session = Depends(get_db)):
    roadmap = db.get(Roadmap, roadmap_id)
    if not roadmap:
        raise HTTPException(404, "Roadmap not found")
    milestones = list(db.scalars(select(Milestone).where(Milestone.roadmap_id == roadmap_id).order_by(Milestone.order_index)))
    items = list(db.scalars(select(RoadmapItem).join(Milestone).where(Milestone.roadmap_id == roadmap_id).order_by(Milestone.order_index, RoadmapItem.order_index)))
    return {"roadmap": RoadmapRead.model_validate(roadmap).model_dump(), "status": roadmap_status(db, roadmap),
            "milestones": [MilestoneRead.model_validate(x).model_dump() for x in milestones],
            "items": [RoadmapItemRead.model_validate(x).model_dump() for x in items]}


@router.patch("/roadmaps/{roadmap_id}", response_model=RoadmapRead)
def update_roadmap(roadmap_id: str, payload: RoadmapUpdate, db: Session = Depends(get_db)):
    roadmap = db.get(Roadmap, roadmap_id)
    if not roadmap:
        raise HTTPException(404, "Roadmap not found")
    for field, value in payload.model_dump(exclude_unset=True).items():
        setattr(roadmap, field, value)
    db.commit(); db.refresh(roadmap)
    return roadmap


@router.delete("/roadmaps/{roadmap_id}")
def delete_roadmap(roadmap_id: str, db: Session = Depends(get_db)):
    """Remove a roadmap and its dependent planning records in one transaction."""
    roadmap = db.get(Roadmap, roadmap_id)
    if not roadmap:
        raise HTTPException(404, "Roadmap not found")
    milestone_ids = list(db.scalars(select(Milestone.id).where(Milestone.roadmap_id == roadmap_id)))
    if milestone_ids:
        item_ids = list(db.scalars(select(RoadmapItem.id).where(RoadmapItem.milestone_id.in_(milestone_ids))))
        if item_ids:
            db.execute(delete(CheckIn).where(CheckIn.roadmap_item_id.in_(item_ids)))
            db.execute(delete(StudySession).where(StudySession.roadmap_item_id.in_(item_ids)))
            db.execute(delete(Note).where(Note.roadmap_item_id.in_(item_ids)))
        db.execute(delete(RoadmapItem).where(RoadmapItem.milestone_id.in_(milestone_ids)))
        db.execute(delete(Milestone).where(Milestone.id.in_(milestone_ids)))
    db.execute(delete(RecoveryAction).where(RecoveryAction.roadmap_id == roadmap_id))
    db.delete(roadmap)
    db.commit()
    return {"deleted": True, "id": roadmap_id}


@router.post("/roadmaps/{roadmap_id}/recovery")
def recover_roadmap(roadmap_id: str, payload: RecoveryRequest, db: Session = Depends(get_db)):
    roadmap = db.get(Roadmap, roadmap_id)
    if not roadmap:
        raise HTTPException(404, "Roadmap not found")
    result = apply_recovery(db, roadmap, payload)
    db.refresh(roadmap)
    return {"roadmap_id": roadmap.id, "recovery": result, "status": roadmap_status(db, roadmap)}


@router.post("/roadmaps/{roadmap_id}/milestones", response_model=MilestoneRead)
def create_milestone(roadmap_id: str, payload: MilestoneCreate, db: Session = Depends(get_db)):
    if not db.get(Roadmap, roadmap_id):
        raise HTTPException(404, "Roadmap not found")
    data = payload.model_dump()
    if data["order_index"] is None:
        last_order = db.scalar(select(func.max(Milestone.order_index)).where(Milestone.roadmap_id == roadmap_id))
        data["order_index"] = 0 if last_order is None else last_order + 1
    milestone = Milestone(roadmap_id=roadmap_id, **data)
    db.add(milestone); db.commit(); db.refresh(milestone)
    return milestone


@router.post("/roadmaps/{roadmap_id}/items", response_model=RoadmapItemRead)
def create_roadmap_item(roadmap_id: str, payload: RoadmapItemCreate, db: Session = Depends(get_db)):
    if not db.get(Roadmap, roadmap_id):
        raise HTTPException(404, "Roadmap not found")
    data = payload.model_dump()
    milestone_id = data.pop("milestone_id")
    if milestone_id:
        milestone = db.get(Milestone, milestone_id)
        if not milestone or milestone.roadmap_id != roadmap_id:
            raise HTTPException(422, "Milestone does not belong to this roadmap")
    else:
        milestone = db.scalar(select(Milestone).where(Milestone.roadmap_id == roadmap_id).order_by(Milestone.order_index))
        if not milestone:
            milestone = Milestone(roadmap_id=roadmap_id, title="Items", order_index=0)
            db.add(milestone); db.flush()
    if data["order_index"] is None:
        last_order = db.scalar(select(func.max(RoadmapItem.order_index)).where(RoadmapItem.milestone_id == milestone.id))
        data["order_index"] = 0 if last_order is None else last_order + 1
    item = RoadmapItem(milestone_id=milestone.id, **data)
    db.add(item); db.commit(); db.refresh(item)
    return item


@router.patch("/roadmap-items/{item_id}", response_model=RoadmapItemRead)
def update_roadmap_item(item_id: str, payload: RoadmapItemUpdate, db: Session = Depends(get_db)):
    item = db.get(RoadmapItem, item_id)
    if not item:
        raise HTTPException(404, "Roadmap item not found")
    data = payload.model_dump(exclude_unset=True)
    if "milestone_id" in data and data["milestone_id"]:
        if not db.get(Milestone, data["milestone_id"]):
            raise HTTPException(422, "Milestone not found")
    if data.get("status") == "completed":
        data["progress"] = 100
        data["completion_date"] = date.today().isoformat()
    elif data.get("status") in {"pending", "in_progress"} and item.status == "completed":
        data["completion_date"] = None
    for field, value in data.items():
        setattr(item, field, value)
    db.commit(); db.refresh(item)
    return item


@router.delete("/roadmap-items/{item_id}")
def delete_roadmap_item(item_id: str, db: Session = Depends(get_db)):
    item = db.get(RoadmapItem, item_id)
    if not item:
        raise HTTPException(404, "Roadmap item not found")
    db.execute(delete(CheckIn).where(CheckIn.roadmap_item_id == item_id))
    db.execute(delete(StudySession).where(StudySession.roadmap_item_id == item_id))
    db.execute(delete(Note).where(Note.roadmap_item_id == item_id))
    db.delete(item)
    db.commit()
    return {"deleted": True, "id": item_id}


@router.post("/check-ins", response_model=CheckInRead)
def create_checkin(payload: CheckInCreate, db: Session = Depends(get_db)):
    if not payload.goal_id and not payload.roadmap_item_id:
        raise HTTPException(422, "A goal or roadmap item is required")
    if payload.goal_id and not db.get(Goal, payload.goal_id):
        raise HTTPException(404, "Goal not found")
    item = db.get(RoadmapItem, payload.roadmap_item_id) if payload.roadmap_item_id else None
    if payload.roadmap_item_id and not item:
        raise HTTPException(404, "Roadmap item not found")
    checkin = CheckIn(**payload.model_dump())
    if item:
        item.progress = payload.progress_percent
        if payload.result == "complete":
            item.status, item.progress, item.completion_date = "completed", 100, payload.date
        elif payload.result == "partial":
            item.status = "in_progress"
    db.add(checkin); db.commit(); db.refresh(checkin)
    return checkin


@router.get("/progress/today")
def get_progress_today(today: date | None = None, db: Session = Depends(get_db)):
    return today_progress(db, today)


@router.get("/progress/weekly")
def get_progress_weekly(week_start: date | None = None, db: Session = Depends(get_db)):
    start = week_start or (date.today() - timedelta(days=date.today().weekday()))
    report = planned_vs_actual(db, start, start + timedelta(days=6))
    statuses = [roadmap_status(db, roadmap, start + timedelta(days=6)) for roadmap in db.scalars(select(Roadmap).where(Roadmap.status == "active"))]
    return {"week_start": start.isoformat(), "week_end": (start + timedelta(days=6)).isoformat(), "days": report,
            "roadmap_statuses": statuses, "overdue": sum(x["overdue"] for x in statuses),
            "behind": sum(x["status"] == "BEHIND" for x in statuses)}


@router.post("/focus/sessions", response_model=FocusSessionRead)
def create_focus_session(payload: FocusSessionCreate, db: Session = Depends(get_db)):
    linked_task = db.get(Task, payload.task_id) if payload.task_id else None
    if payload.task_id and not linked_task:
        raise HTTPException(404, "Task not found")
    if payload.goal_id and not db.get(Goal, payload.goal_id):
        raise HTTPException(404, "Goal not found")
    if payload.roadmap_item_id and not db.get(RoadmapItem, payload.roadmap_item_id):
        raise HTTPException(404, "Roadmap item not found")
    session = StudySession(**payload.model_dump())
    if linked_task:
        linked_task.actual_minutes += payload.duration_minutes
    db.add(session); db.commit(); db.refresh(session)
    return session

# --- Extended platform services ---
from app.models import Routine, HabitLog, AuditLog
from app.schemas.common import RoutineCreate, RoutineRead, HabitLogCreate, HabitLogRead, SearchResult, ExportOptions, ImportPayload
from app.services.search import search_all
from app.services.export import snapshot
from app.services.audit import record as audit_record

@router.post("/routines", response_model=RoutineRead)
def create_routine(payload: RoutineCreate, db: Session = Depends(get_db)):
    obj = Routine(**payload.model_dump()); db.add(obj); db.commit(); db.refresh(obj)
    audit_record(db, "create", "routine", obj.id); db.commit()
    return obj

@router.get("/routines", response_model=list[RoutineRead])
def list_routines(db: Session = Depends(get_db)):
    return db.scalars(select(Routine).order_by(Routine.active.desc(), Routine.name)).all()

@router.patch("/routines/{routine_id}", response_model=RoutineRead)
def update_routine(routine_id: str, payload: RoutineCreate, db: Session = Depends(get_db)):
    obj = db.get(Routine, routine_id)
    if not obj: raise HTTPException(404, "Routine not found")
    for key, value in payload.model_dump().items(): setattr(obj, key, value)
    db.commit(); db.refresh(obj); audit_record(db, "update", "routine", obj.id); db.commit(); return obj

@router.delete("/routines/{routine_id}")
def delete_routine(routine_id: str, db: Session = Depends(get_db)):
    obj = db.get(Routine, routine_id)
    if not obj: raise HTTPException(404, "Routine not found")
    obj.active = False; db.commit(); audit_record(db, "deactivate", "routine", obj.id); db.commit()
    return {"deleted": True, "id": routine_id}

@router.post("/habits/{habit_id}/logs", response_model=HabitLogRead)
def log_habit(habit_id: str, payload: HabitLogCreate, db: Session = Depends(get_db)):
    if not db.get(Habit, habit_id): raise HTTPException(404, "Habit not found")
    if payload.habit_id != habit_id: raise HTTPException(400, "habit_id does not match path")
    obj = HabitLog(**payload.model_dump()); db.add(obj); db.commit(); db.refresh(obj)
    return obj

@router.get("/habits/{habit_id}/logs", response_model=list[HabitLogRead])
def habit_logs(habit_id: str, db: Session = Depends(get_db)):
    if not db.get(Habit, habit_id): raise HTTPException(404, "Habit not found")
    return db.scalars(select(HabitLog).where(HabitLog.habit_id == habit_id).order_by(HabitLog.completed_at.desc())).all()

@router.get("/habits/{habit_id}/streak")
def habit_streak(habit_id: str, db: Session = Depends(get_db)):
    if not db.get(Habit, habit_id): raise HTTPException(404, "Habit not found")
    rows = db.scalars(select(HabitLog).where(HabitLog.habit_id == habit_id, or_(HabitLog.note.is_(None), ~HabitLog.note.startswith("__FAILED__:"))).order_by(HabitLog.completed_at.desc())).all()
    days = sorted({r.completed_at.date() for r in rows}, reverse=True)
    if not days: return {"habit_id": habit_id, "current_streak": 0, "longest_streak": 0, "completed_days": 0}
    longest = current = 1
    for i in range(1, len(days)):
        if (days[i-1] - days[i]).days == 1:
            current += 1; longest = max(longest, current)
        else:
            current = 1
    from datetime import date, timedelta
    today = date.today()
    current_streak = 0
    cursor = today
    dayset = set(days)
    if cursor not in dayset: cursor = today - timedelta(days=1)
    while cursor in dayset:
        current_streak += 1; cursor -= timedelta(days=1)
    return {"habit_id": habit_id, "current_streak": current_streak, "longest_streak": longest, "completed_days": len(dayset)}

@router.get("/search", response_model=list[SearchResult])
def search(q: str = Query(min_length=1, max_length=200), limit: int = Query(50, ge=1, le=100), db: Session = Depends(get_db)):
    return search_all(db, q, limit)

@router.get("/export")
def export_data(include_sensitive: bool = False, db: Session = Depends(get_db)):
    return snapshot(db, include_sensitive=include_sensitive)

@router.post("/import")
def import_data(payload: ImportPayload, db: Session = Depends(get_db)):
    from app.models import Event, Task, TaskSubtask, Plan, Expense, Goal, DistractionLog, Habit, HabitLog, MedicineRecord, HealthLog, StudySession, ReadingSession, Project, Note, DailyReflection, Routine
    registry = {m.__tablename__: m for m in [Event, Task, TaskSubtask, Plan, Expense, Goal, DistractionLog, Habit, HabitLog, MedicineRecord, HealthLog, StudySession, ReadingSession, Project, Note, DailyReflection, Routine]}
    inserted = 0; skipped = 0
    for table, rows in payload.data.items():
        model = registry.get(table)
        if not model or not isinstance(rows, list): continue
        for raw in rows:
            if not isinstance(raw, dict) or "id" not in raw: continue
            if db.get(model, raw["id"]): skipped += 1; continue
            allowed = {c.name: c for c in model.__table__.columns}
            values = {}
            for k, v in raw.items():
                if k not in allowed: continue
                col = allowed[k]
                if v is not None and str(col.type).upper().startswith("DATETIME") and isinstance(v, str):
                    try: v = datetime.fromisoformat(v.replace("Z", "+00:00"))
                    except ValueError: continue
                values[k] = v
            obj = model(**values)
            db.add(obj); inserted += 1
    db.commit()
    audit_record(db, "import", "database", None); db.commit()
    return {"inserted": inserted, "skipped_existing": skipped}

@router.get("/audit")
def audit_logs(limit: int = Query(100, ge=1, le=500), db: Session = Depends(get_db)):
    rows = db.scalars(select(AuditLog).order_by(AuditLog.created_at.desc()).limit(limit)).all()
    return [{"id": r.id, "action": r.action, "entity_type": r.entity_type, "entity_id": r.entity_id, "device_id": r.device_id, "created_at": r.created_at} for r in rows]

@router.get("/analytics/weekly/{week_start}")
def get_weekly_report(week_start: date, db: Session = Depends(get_db)):
    from app.services.analytics import weekly_report
    return weekly_report(db, week_start)

@router.get("/routines/{routine_id}/occurrences/{day}")
def routine_occurrence(routine_id: str, day: date, db: Session = Depends(get_db)):
    obj = db.get(Routine, routine_id)
    if not obj: raise HTTPException(404, "Routine not found")
    weekday = day.weekday()
    cadence = obj.cadence.lower()
    occurs = cadence == "daily" or (cadence == "weekdays" and weekday < 5) or (cadence == "weekends" and weekday >= 5)
    if cadence.startswith("weekly:"):
        names = {"monday":0,"tuesday":1,"wednesday":2,"thursday":3,"friday":4,"saturday":5,"sunday":6}
        occurs = names.get(cadence.split(":",1)[1].lower()) == weekday
    return {"routine_id": routine_id, "date": day.isoformat(), "occurs": occurs, "start_time": obj.start_time, "duration_minutes": obj.duration_minutes}

@router.post("/routines/{routine_id}/materialize/{day}", response_model=EventRead)
def materialize_routine(routine_id: str, day: date, db: Session = Depends(get_db)):
    obj = db.get(Routine, routine_id)
    if not obj or not obj.active: raise HTTPException(404, "Active routine not found")
    weekday = day.weekday(); cadence = obj.cadence.lower()
    occurs = cadence == "daily" or (cadence == "weekdays" and weekday < 5) or (cadence == "weekends" and weekday >= 5)
    if cadence.startswith("weekly:"):
        names = {"monday":0,"tuesday":1,"wednesday":2,"thursday":3,"friday":4,"saturday":5,"sunday":6}
        occurs = names.get(cadence.split(":",1)[1].lower()) == weekday
    if not occurs: raise HTTPException(409, "Routine does not occur on this date")
    from datetime import time
    hh, mm = (map(int, obj.start_time.split(":")) if obj.start_time else (9, 0))
    start = datetime.combine(day, time(hh, mm), tzinfo=timezone.utc)
    existing = db.scalar(select(Event).where(Event.title == obj.name, Event.start_at == start, Event.category == obj.category, Event.deleted.is_(False)))
    if existing: return existing
    event = Event(title=obj.name, category=obj.category, start_at=start, duration_minutes=obj.duration_minutes, status="planned", source_device_id="laptop", privacy_class="private")
    db.add(event); db.commit(); db.refresh(event); audit_record(db, "materialize", "routine", routine_id); db.commit(); return event

@router.post("/exams", response_model=ExamRead)
def create_exam(payload: ExamCreate, db: Session = Depends(get_db)):
    obj = Exam(**payload.model_dump())
    db.add(obj); db.commit(); db.refresh(obj)
    return obj

@router.get("/exams", response_model=list[ExamRead])
def list_exams(db: Session = Depends(get_db)):
    return db.scalars(select(Exam).order_by(Exam.date.desc())).all()

@router.patch("/exams/{exam_id}", response_model=ExamRead)
def update_exam(exam_id: str, payload: ExamUpdate, db: Session = Depends(get_db)):
    obj = db.get(Exam, exam_id)
    if not obj: raise HTTPException(404, "Exam not found")
    for key, value in payload.model_dump(exclude_unset=True).items(): setattr(obj, key, value)
    db.commit(); db.refresh(obj); return obj

@router.delete("/exams/{exam_id}")
def delete_exam(exam_id: str, db: Session = Depends(get_db)):
    obj = db.get(Exam, exam_id)
    if not obj: raise HTTPException(404, "Exam not found")
    db.execute(delete(ExamTopic).where(ExamTopic.exam_id == exam_id))
    db.delete(obj); db.commit()
    return {"deleted": True, "id": exam_id}

@router.post("/exams/{exam_id}/topics", response_model=ExamTopicRead)
def create_exam_topic(exam_id: str, payload: ExamTopicCreate, db: Session = Depends(get_db)):
    if not db.get(Exam, exam_id): raise HTTPException(404, "Exam not found")
    obj = ExamTopic(exam_id=exam_id, **payload.model_dump())
    db.add(obj); db.commit(); db.refresh(obj)
    return obj

@router.get("/exams/{exam_id}/topics", response_model=list[ExamTopicRead])
def list_exam_topics(exam_id: str, db: Session = Depends(get_db)):
    if not db.get(Exam, exam_id): raise HTTPException(404, "Exam not found")
    return db.scalars(select(ExamTopic).where(ExamTopic.exam_id == exam_id).order_by(ExamTopic.created_at)).all()

@router.patch("/topics/{topic_id}", response_model=ExamTopicRead)
def update_exam_topic(topic_id: str, payload: ExamTopicUpdate, db: Session = Depends(get_db)):
    obj = db.get(ExamTopic, topic_id)
    if not obj: raise HTTPException(404, "Topic not found")
    for key, value in payload.model_dump(exclude_unset=True).items(): setattr(obj, key, value)
    db.commit(); db.refresh(obj); return obj

@router.delete("/topics/{topic_id}")
def delete_exam_topic(topic_id: str, db: Session = Depends(get_db)):
    obj = db.get(ExamTopic, topic_id)
    if not obj: raise HTTPException(404, "Topic not found")
    db.delete(obj); db.commit(); return {"deleted": True, "id": topic_id}
