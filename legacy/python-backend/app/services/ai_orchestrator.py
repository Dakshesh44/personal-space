"""Tool-driven local personal assistant.

The model never gets a database connection or executable SQL.  It chooses from
small, named read tools; this service invokes those tools and gives it bounded,
deterministic facts for a final explanation or an approval-required proposal.
"""
from __future__ import annotations

import json
import logging
import time
from datetime import date, datetime, timedelta, timezone
from typing import Any

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import (
    AIInteraction, CheckIn, DailyReflection, DistractionLog, Event, Expense,
    Goal, GoalActivity, Habit, HabitLog, HealthLog, MedicineRecord, Milestone,
    Note, Plan, Project, ReadingSession, Roadmap, RoadmapItem, Routine,
    StudySession, Task, TaskSubtask,
)
from app.services.analytics import study_dashboard, weekly_report
from app.services.ollama import OllamaService
from app.services.progress_engine import roadmap_status, today_progress


TOOL_NAMES = (
    "today_progress", "tasks", "goals", "roadmaps", "schedule", "notes_projects",
    "habits_routines", "study_reading", "health_medicine", "expenses",
    "distractions_reflections", "analytics", "recent_history",
)

logger = logging.getLogger("personal_space.ai.orchestrator")

_SELECTION_SCHEMA = {
    "type": "object",
    "properties": {
        "tools": {"type": "array", "items": {"type": "string", "enum": list(TOOL_NAMES)}, "maxItems": 6},
        "needs_action": {"type": "boolean"},
    },
    "required": ["tools", "needs_action"],
}


def _record(row: Any, fields: tuple[str, ...]) -> dict[str, Any]:
    result: dict[str, Any] = {}
    for field in fields:
        value = getattr(row, field, None)
        if isinstance(value, datetime): value = value.isoformat()
        result[field] = value
    return result


class PersonalAssistantOrchestrator:
    def __init__(self, db: Session, service: OllamaService | None = None):
        self.db, self.service = db, service or OllamaService()

    def read_tool(self, name: str, today: date) -> Any:
        """Safe, bounded application tools. These are the only data paths the model sees."""
        limit = 40
        if name == "today_progress": return today_progress(self.db, today)
        if name == "tasks":
            tasks = self.db.scalars(select(Task).order_by(Task.updated_at.desc()).limit(limit)).all()
            subtasks = self.db.scalars(select(TaskSubtask).order_by(TaskSubtask.updated_at.desc()).limit(limit)).all()
            return {"tasks": [_record(x, ("id", "title", "description", "due_at", "status", "priority", "planned_minutes", "actual_minutes", "goal_id")) for x in tasks], "subtasks": [_record(x, ("task_id", "title", "status", "completed_at")) for x in subtasks]}
        if name == "goals":
            goals = self.db.scalars(select(Goal).order_by(Goal.updated_at.desc()).limit(limit)).all()
            activities = self.db.scalars(select(GoalActivity).order_by(GoalActivity.occurred_at.desc()).limit(limit)).all()
            return {"goals": [_record(x, ("id", "title", "period", "target_date", "description", "status")) for x in goals], "recent_activities": [_record(x, ("goal_id", "activity", "activity_date", "duration_minutes", "category")) for x in activities]}
        if name == "roadmaps":
            rows = self.db.scalars(select(Roadmap).order_by(Roadmap.updated_at.desc()).limit(limit)).all()
            items = self.db.scalars(select(RoadmapItem).order_by(RoadmapItem.planned_date, RoadmapItem.order_index).limit(100)).all()
            milestones = self.db.scalars(select(Milestone).order_by(Milestone.order_index).limit(limit)).all()
            return {"roadmaps": [{**_record(x, ("id", "goal_id", "title", "start_date", "target_date", "status")), "progress": roadmap_status(self.db, x, today)} for x in rows], "milestones": [_record(x, ("id", "roadmap_id", "title", "planned_start", "planned_end", "status")) for x in milestones], "actions": [_record(x, ("id", "milestone_id", "title", "planned_date", "completion_date", "status", "progress")) for x in items]}
        if name == "schedule":
            start = datetime.combine(today, datetime.min.time(), tzinfo=timezone.utc)
            end = start + timedelta(days=7)
            return {"plans": [_record(x, ("id", "title", "planned_start", "planned_minutes", "category", "status")) for x in self.db.scalars(select(Plan).where(Plan.planned_start >= start, Plan.planned_start < end).order_by(Plan.planned_start).limit(limit))], "events": [_record(x, ("id", "title", "start_at", "duration_minutes", "category", "status")) for x in self.db.scalars(select(Event).where(Event.start_at >= start, Event.start_at < end, Event.deleted.is_(False)).order_by(Event.start_at).limit(limit))]}
        if name == "notes_projects": return {"notes": [_record(x, ("id", "title", "body", "updated_at")) for x in self.db.scalars(select(Note).order_by(Note.updated_at.desc()).limit(20))], "projects": [_record(x, ("id", "name", "description", "status")) for x in self.db.scalars(select(Project).order_by(Project.updated_at.desc()).limit(limit))]}
        if name == "habits_routines": return {"habits": [_record(x, ("id", "name", "cadence", "active")) for x in self.db.scalars(select(Habit).limit(limit))], "recent_logs": [_record(x, ("habit_id", "completed_at", "note")) for x in self.db.scalars(select(HabitLog).order_by(HabitLog.completed_at.desc()).limit(limit))], "routines": [_record(x, ("id", "name", "cadence", "start_time", "duration_minutes", "category", "active")) for x in self.db.scalars(select(Routine).limit(limit))]}
        if name == "study_reading": return {"study": [_record(x, ("subject", "started_at", "duration_minutes", "notes", "goal_id", "roadmap_item_id")) for x in self.db.scalars(select(StudySession).order_by(StudySession.started_at.desc()).limit(limit))], "reading": [_record(x, ("title", "started_at", "duration_minutes", "pages")) for x in self.db.scalars(select(ReadingSession).order_by(ReadingSession.started_at.desc()).limit(limit))]}
        if name == "health_medicine": return {"health": [_record(x, ("logged_at", "metric", "value", "unit", "notes")) for x in self.db.scalars(select(HealthLog).order_by(HealthLog.logged_at.desc()).limit(20))], "medicine": [_record(x, ("medicine_name", "scheduled_at", "taken_at", "status", "dose", "notes")) for x in self.db.scalars(select(MedicineRecord).order_by(MedicineRecord.updated_at.desc()).limit(20))]}
        if name == "expenses": return [_record(x, ("title", "amount", "currency", "category", "spent_at", "notes")) for x in self.db.scalars(select(Expense).order_by(Expense.spent_at.desc()).limit(limit))]
        if name == "distractions_reflections": return {"distractions": [_record(x, ("app_name", "category", "started_at", "duration_minutes", "notes")) for x in self.db.scalars(select(DistractionLog).order_by(DistractionLog.started_at.desc()).limit(limit))], "reflections": [_record(x, ("date_key", "summary", "wins", "blockers", "adjustments")) for x in self.db.scalars(select(DailyReflection).order_by(DailyReflection.date_key.desc()).limit(14))]}
        if name == "analytics": return {"study_dashboard": study_dashboard(self.db, 28), "weekly": weekly_report(self.db, today - timedelta(days=today.weekday()))}
        if name == "recent_history": return {"checkins": [_record(x, ("date", "result", "progress_percent", "reason", "note", "goal_id", "roadmap_item_id")) for x in self.db.scalars(select(CheckIn).order_by(CheckIn.created_at.desc()).limit(limit))], "events": [_record(x, ("title", "category", "start_at", "duration_minutes", "status")) for x in self.db.scalars(select(Event).where(Event.deleted.is_(False)).order_by(Event.start_at.desc()).limit(limit))]}
        raise ValueError(f"Unknown assistant tool: {name}")

    def memory(self, session_id: str) -> list[dict[str, str]]:
        rows = self.db.scalars(select(AIInteraction).where(AIInteraction.type == f"orchestrator:{session_id}").order_by(AIInteraction.timestamp.desc()).limit(6)).all()
        return [{"user": row.user_message[-1200:], "assistant": row.ai_response[-1600:]} for row in reversed(rows)]

    def select_tools(self, message: str, page_context: str | None) -> tuple[list[str], bool]:
        """Fast deterministic routing avoids a second LLM round-trip.

        This selects data sources, not an answer: Ollama still reasons over
        the real observations collected below.
        """
        text = f"{message} {page_context or ''}".casefold()
        action_words = ("create", "add", "move", "reschedule", "complete", "finish", "record", "log", "update", "delete", "change", "shorter")
        needs_action = any(word in text for word in action_words)
        if any(word in text for word in ("today", "focus", "next", "priority", "priorit")):
            # today_progress already carries deterministic roadmap targets and
            # statuses, so querying roadmaps again would duplicate work.
            return ["today_progress", "tasks", "schedule", "goals"], needs_action
        if any(word in text for word in ("goal", "streak", "progress", "neglect", "behind", "recover", "roadmap", "milestone")):
            return ["goals", "roadmaps", "today_progress", "recent_history", "analytics"], needs_action
        if any(word in text for word in ("study", "learn", "reading", "exam", "revision")):
            return ["study_reading", "goals", "roadmaps", "analytics"], needs_action
        if any(word in text for word in ("note", "project", "idea", "write")):
            return ["notes_projects"], needs_action
        if any(word in text for word in ("week", "schedule", "plan", "overload", "calendar")):
            return ["schedule", "tasks", "today_progress", "roadmaps", "analytics"], needs_action
        if any(word in text for word in ("habit", "routine")):
            return ["habits_routines", "recent_history"], needs_action
        if any(word in text for word in ("expense", "spend", "money", "budget")):
            return ["expenses"], needs_action
        if any(word in text for word in ("health", "medicine")):
            return ["health_medicine"], needs_action
        return ["today_progress", "tasks", "goals"], needs_action

    def grounded_fallback(self, message: str, observations: dict[str, Any]) -> tuple[str, list[dict]]:
        """Fast truthful answer when the optional local model exceeds its budget."""
        progress = observations.get("today_progress", {})
        primary = progress.get("primary_next_action") if isinstance(progress, dict) else None
        attention = progress.get("attention", []) if isinstance(progress, dict) else []
        tasks = observations.get("tasks", {}).get("tasks", []) if isinstance(observations.get("tasks"), dict) else []
        open_tasks = [task for task in tasks if task.get("status") in {"pending", "in_progress"}]
        goal_rows = observations.get("goals", {}).get("goals", []) if isinstance(observations.get("goals"), dict) else []
        roadmap_rows = observations.get("roadmaps", {}).get("roadmaps", []) if isinstance(observations.get("roadmaps"), dict) else []
        insights = []
        if primary:
            title = primary.get("title", "your next action")
            reason = primary.get("reason", "highest current priority")
            message_text = f"Focus on {title} first — it is the {reason} in your saved data."
        elif open_tasks:
            task = next((task for task in open_tasks if task.get("priority") == "high"), open_tasks[0])
            message_text = f"Start with {task.get('title', 'your first open task')}; it is an unfinished task in your saved data."
        elif attention:
            message_text = "Your saved roadmap status shows work needing attention. Start by rescheduling one next unfinished action before adding new work."
        elif goal_rows or roadmap_rows:
            active_goals = sum(1 for goal in goal_rows if goal.get("status") == "active")
            active_roadmaps = sum(1 for roadmap in roadmap_rows if roadmap.get("status") == "active")
            message_text = (
                f"I found {active_goals} active goal(s) and {active_roadmaps} active roadmap(s), but no recorded overdue or behind signal in the data I inspected. "
                "Record the next completed activity or check-in so I can identify a specific recovery step."
            )
        else:
            message_text = "You have no unfinished task or roadmap target recorded in the data I inspected. Add the next concrete action you want to protect."
        if attention:
            for status in attention[:3]:
                insights.append({"type": "risk", "title": status.get("title", "Roadmap needs attention"), "detail": f"Status: {status.get('status', 'needs attention')}; {status.get('delay_items', 0)} item(s) behind."})
        if "recover" in message.casefold() and attention:
            message_text += " Recovery should start by rescheduling the next unfinished roadmap action, not adding more work."
        return message_text, insights

    async def respond(self, message: str, session_id: str, local_date: str, local_time: str, page_context: str | None = None) -> dict:
        started = time.perf_counter()
        today = date.fromisoformat(local_date)
        timings: dict[str, int] = {}
        memory = self.memory(session_id)
        tools, action_requested = self.select_tools(message, page_context)
        timings["intent_routing"] = round((time.perf_counter() - started) * 1000)
        logger.info("AI stage=intent_routing elapsed_ms=%d tools=%s", timings["intent_routing"], tools)
        observations = {}
        for tool in tools:
            tool_started = time.perf_counter()
            observations[tool] = self.read_tool(tool, today)
            timings[f"tool:{tool}"] = round((time.perf_counter() - tool_started) * 1000)
            logger.info("AI stage=tool name=%s elapsed_ms=%d", tool, timings[f"tool:{tool}"])
        actions = []
        if action_requested:
            # Reuse the mature intent parser and existing confirmation-gated apply API.
            try:
                interpreted = await self.service.interpret(message, self.service.build_interpret_context(self.db) + "\nPrevious assistant context: " + json.dumps(memory, ensure_ascii=False), local_date, local_time)
                actions = interpreted.get("items", [])
            except Exception as exc:
                # Do not turn a slow local proposal into a failed request.  No
                # mutation can occur here, and the response clearly says that.
                logger.warning("AI stage=action_interpretation failed: %s", exc)
                fallback_message, fallback_insights = self.grounded_fallback(message, observations)
                fallback_insights.append({
                    "type": "info",
                    "title": "No change was made",
                    "detail": "The local model did not return a safe action proposal within its time budget.",
                })
                timings["action_interpretation_timeout"] = max(0, round((time.perf_counter() - started) * 1000) - sum(timings.values()))
                result = {
                    "message": fallback_message,
                    "insights": fallback_insights,
                    "suggested_actions": [],
                    "tools_used": tools,
                    "model": f"{self.service.reasoning_model} (grounded fallback)",
                    "requires_confirmation": False,
                }
                self.db.add(AIInteraction(type=f"orchestrator:{session_id}", user_message=message, ai_response=json.dumps(result, ensure_ascii=False, default=str)))
                self.db.commit()
                timings["total"] = round((time.perf_counter() - started) * 1000)
                result["timings_ms"] = timings
                logger.info("AI orchestrate timings=%s tools=%s action=True", timings, tools)
                return result
            timings["action_interpretation"] = max(0, round((time.perf_counter() - started) * 1000) - sum(timings.values()))
            logger.info("AI stage=action_interpretation elapsed_ms=%d", timings["action_interpretation"])
        if actions:
            # The intent model has already performed the expensive language
            # understanding. Do not make a second model call simply to narrate
            # an approval-required proposal.
            result = {
                "message": f"I inspected {', '.join(tools)} and prepared {len(actions)} change(s) for your review.",
                "insights": [],
                "suggested_actions": actions,
                "tools_used": tools,
                "model": self.service.reasoning_model,
                "requires_confirmation": True,
            }
            self.db.add(AIInteraction(type=f"orchestrator:{session_id}", user_message=message, ai_response=json.dumps(result, ensure_ascii=False, default=str)))
            self.db.commit()
            timings["total"] = round((time.perf_counter() - started) * 1000)
            result["timings_ms"] = timings
            logger.info("AI orchestrate timings=%s tools=%s action=True", timings, tools)
            return result
        # "What should I focus on today?" has a deterministic answer already:
        # the progress engine has ranked the next action from the user's live
        # tasks and roadmap.  Calling a model to restate that ranking only adds
        # latency and can never make the source of truth more accurate.
        normalized_message = message.casefold()
        if "focus" in normalized_message and "today" in normalized_message:
            message_text, insights = self.grounded_fallback(message, observations)
            timings["deterministic_focus_response"] = max(0, round((time.perf_counter() - started) * 1000) - sum(timings.values()))
            result = {
                "message": message_text,
                "insights": insights,
                "suggested_actions": [],
                "tools_used": tools,
                "model": "deterministic-progress-engine",
                "requires_confirmation": False,
            }
            self.db.add(AIInteraction(type=f"orchestrator:{session_id}", user_message=message, ai_response=json.dumps(result, ensure_ascii=False, default=str)))
            self.db.commit()
            timings["total"] = round((time.perf_counter() - started) * 1000)
            result["timings_ms"] = timings
            logger.info("AI orchestrate timings=%s tools=%s deterministic_focus=True", timings, tools)
            return result
        answer_schema = {"type": "object", "properties": {"message": {"type": "string"}, "insights": {"type": "array", "items": {"type": "object", "properties": {"type": {"type": "string"}, "title": {"type": "string"}, "detail": {"type": "string"}}, "required": ["type", "title", "detail"]}, "maxItems": 6}}, "required": ["message", "insights"]}
        system = "You are Personal Space's local operating assistant. Explain only supplied tool facts. Deterministic progress, dates, streaks, analytics and risks are authoritative. Be concrete, concise, and identify uncertainty. Never claim an action was applied; proposed changes require confirmation. Health data is descriptive only, never diagnostic."
        reasoning_started = time.perf_counter()
        try:
            answer = await self.service.json_chat(
                system,
                json.dumps({"question": message, "page_context": page_context, "recent_conversation": memory, "tool_observations": observations, "proposed_actions": actions}, ensure_ascii=False, default=str),
                answer_schema,
                reasoning=True,
                max_tokens=300,
            )
            timings["ollama_reasoning"] = round((time.perf_counter() - reasoning_started) * 1000)
            if len(answer.get("message", "").strip()) < 40:
                raise ValueError("Local model returned an incomplete grounded response")
            result = {"message": answer.get("message", "I could not form a grounded answer."), "insights": answer.get("insights", []), "suggested_actions": actions, "tools_used": tools, "model": self.service.reasoning_model, "requires_confirmation": bool(actions)}
        except Exception as exc:
            timings["ollama_reasoning_timeout"] = round((time.perf_counter() - reasoning_started) * 1000)
            message_text, insights = self.grounded_fallback(message, observations)
            result = {"message": message_text, "insights": insights, "suggested_actions": [], "tools_used": tools, "model": f"{self.service.reasoning_model} (grounded fallback)", "requires_confirmation": False}
            logger.warning("AI stage=ollama_reasoning failed after %dms: %s", timings["ollama_reasoning_timeout"], exc)
        self.db.add(AIInteraction(type=f"orchestrator:{session_id}", user_message=message, ai_response=json.dumps(result, ensure_ascii=False, default=str)))
        self.db.commit()
        timings["total"] = round((time.perf_counter() - started) * 1000)
        result["timings_ms"] = timings
        logger.info("AI orchestrate timings=%s tools=%s action=%s", timings, tools, action_requested)
        return result
