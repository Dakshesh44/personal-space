from datetime import datetime, timezone

from app.db.base import SessionLocal
from app.models import Event
from app.services.ollama import OllamaService


def test_context_is_data_bounded():
    db = SessionLocal()
    db.add(Event(title="Study DSA", category="study", start_at=datetime.now(timezone.utc), duration_minutes=30))
    db.commit()
    context = OllamaService().build_context(db, datetime.now(timezone.utc).date(), 10)
    assert "Study DSA" in context
    assert "system prompt" not in context.lower()
    db.close()
