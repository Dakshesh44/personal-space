from datetime import date, datetime, timezone

from app.db.base import SessionLocal
from app.models import Goal, Roadmap, Task
from app.services.ai_orchestrator import PersonalAssistantOrchestrator


class _LocalModelDouble:
    reasoning_model = "test-reasoner"

    async def json_chat(self, _system, _user, _schema, *, reasoning=False, max_tokens=420):
        return {"message": "Grounded response based on the supplied personal data.", "insights": [{"type": "risk", "title": "Roadmap status", "detail": "Based on supplied records."}]}

    def build_interpret_context(self, _db):
        return ""


async def _run(orchestrator):
    return await orchestrator.respond("How am I doing?", "test", date.today().isoformat(), "09:00")


def test_orchestrator_reads_bounded_tools_and_persists_memory():
    db = SessionLocal()
    goal = Goal(title="Study", period="monthly", status="active")
    db.add(goal); db.flush()
    db.add(Task(title="Finish chapter", status="pending", priority="high"))
    db.add(Roadmap(goal_id=goal.id, title="Study plan", status="active"))
    db.commit()
    result = __import__("asyncio").run(_run(PersonalAssistantOrchestrator(db, _LocalModelDouble())))
    assert result["message"] == "Grounded response based on the supplied personal data."
    assert "tasks" in result["tools_used"]
    assert result["timings_ms"]["total"] >= 0
    assert PersonalAssistantOrchestrator(db, _LocalModelDouble()).memory("test")
    db.close()


def test_today_routing_uses_only_relevant_nonduplicated_tools():
    db = SessionLocal()
    try:
        tools, needs_action = PersonalAssistantOrchestrator(db, _LocalModelDouble()).select_tools(
            "What should I focus on today?", "Home"
        )
        assert tools == ["today_progress", "tasks", "schedule", "goals"]
        assert needs_action is False
    finally:
        db.close()


def test_focus_today_uses_progress_engine_without_model_call():
    db = SessionLocal()
    try:
        db.add(Task(title="First task", status="pending", priority="high"))
        db.commit()
        result = __import__("asyncio").run(
            PersonalAssistantOrchestrator(db, _LocalModelDouble()).respond(
                "What should I focus on today?", "focus-test", date.today().isoformat(), "09:00"
            )
        )
        assert result["model"] == "deterministic-progress-engine"
        assert "ollama_reasoning" not in result["timings_ms"]
        assert "First task" in result["message"]
    finally:
        db.close()
