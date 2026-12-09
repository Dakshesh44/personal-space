from datetime import datetime, timezone
from sqlalchemy import select
from sqlalchemy.orm import Session
from app.models import Event, Task, TaskSubtask, Plan, Expense, Goal, DistractionLog, Habit, HabitLog, MedicineRecord, HealthLog, StudySession, ReadingSession, Project, Note, DailyReflection, Routine

MODELS = [Event, Task, TaskSubtask, Plan, Expense, Goal, DistractionLog, Habit, HabitLog, MedicineRecord, HealthLog, StudySession, ReadingSession, Project, Note, DailyReflection, Routine]
SENSITIVE = {MedicineRecord, HealthLog}

def _row(row):
    return {c.name: getattr(row, c.name) for c in row.__table__.columns}

def snapshot(db: Session, include_sensitive: bool = False):
    data = {}
    for model in MODELS:
        if model in SENSITIVE and not include_sensitive:
            continue
        rows = db.scalars(select(model)).all()
        data[model.__tablename__] = [_row(r) for r in rows]
    return {"version": 1, "exported_at": datetime.now(timezone.utc), "data": data}
