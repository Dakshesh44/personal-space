from datetime import datetime, timezone

from app.db.base import SessionLocal
from app.models import Event, Expense, Plan
from app.services.analytics import daily_summary


def test_planned_vs_actual():
    db = SessionLocal()
    day = datetime(2026, 9, 26, 8, tzinfo=timezone.utc)
    db.add(Plan(title="DSA", planned_start=day, planned_minutes=90, category="study"))
    db.add(Event(title="DSA", category="study", start_at=day, duration_minutes=40))
    db.add(Expense(title="Lunch", amount=500, currency="INR", category="food", spent_at=day))
    db.commit()
    result = daily_summary(db, day.date())
    assert result["planned_minutes"] == 90
    assert result["actual_minutes"] == 40
    assert result["variance_minutes"] == -50
    assert result["expenses_by_currency"] == {"INR": 500}
    assert result["expense_count"] == 1
    db.close()
