from sqlalchemy import or_, select
from sqlalchemy.orm import Session
from app.models import DailyReflection, DistractionLog, Event, Expense, Goal, Habit, HealthLog, MedicineRecord, Note, Plan, Project, ReadingSession, Routine, StudySession, Task, TaskSubtask


def search_all(db: Session, q: str, limit: int = 50):
    q = q.strip()
    if not q:
        return []
    like = f"%{q}%"
    results = []
    sources = [
        (Event, [Event.title, Event.category, Event.notes], "event"),
        (Task, [Task.title, Task.description], "task"),
        (TaskSubtask, [TaskSubtask.title], "subtask"),
        (Goal, [Goal.title, Goal.description, Goal.period], "goal"),
        (DistractionLog, [DistractionLog.app_name, DistractionLog.category, DistractionLog.notes], "distraction"),
        (Plan, [Plan.title, Plan.category], "plan"),
        (Expense, [Expense.title, Expense.category, Expense.notes], "expense"),
        (Note, [Note.title, Note.body], "note"),
        (DailyReflection, [DailyReflection.date_key, DailyReflection.summary, DailyReflection.wins, DailyReflection.blockers, DailyReflection.adjustments], "reflection"),
        (Project, [Project.name, Project.description], "project"),
        (MedicineRecord, [MedicineRecord.medicine_name, MedicineRecord.notes], "medicine"),
        (HealthLog, [HealthLog.metric, HealthLog.notes], "health"),
        (StudySession, [StudySession.subject, StudySession.notes], "study"),
        (ReadingSession, [ReadingSession.title], "reading"),
        (Habit, [Habit.name, Habit.cadence], "habit"),
        (Routine, [Routine.name, Routine.cadence], "routine"),
    ]
    for model, fields, kind in sources:
        stmt = select(model)
        stmt = stmt.where(or_(*[field.ilike(like) for field in fields]))
        if hasattr(model, "deleted"):
            stmt = stmt.where(model.deleted.is_(False))
        rows = db.scalars(stmt.limit(limit)).all()
        for row in rows:
            title = getattr(row, "title", None) or getattr(row, "name", None) or getattr(row, "medicine_name", None) or getattr(row, "metric", None) or getattr(row, "subject", None) or getattr(row, "date_key", None)
            body = getattr(row, "body", None) or getattr(row, "description", None) or getattr(row, "notes", None) or getattr(row, "summary", None) or getattr(row, "wins", None) or getattr(row, "blockers", None)
            results.append({"type": kind, "id": row.id, "title": title or kind, "snippet": body[:180] if body else None, "updated_at": getattr(row, "updated_at", None)})
    results.sort(key=lambda x: x["updated_at"] or "", reverse=True)
    return results[:limit]
