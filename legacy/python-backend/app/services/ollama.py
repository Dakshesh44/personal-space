from __future__ import annotations

import json
import logging
import re
import time
from datetime import date, datetime

import httpx
from pydantic import ValidationError
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import settings
from app.models import Event, Goal, Habit, MedicineRecord, Note, Plan, Routine, Task
from app.schemas.common import AIActionBatch, AIActionIntent
from app.services.analytics import daily_summary, day_bounds


_MONEY = re.compile(
    r"(?P<prefix_currency>₹|\$|\bINR\b|\bUSD\b|\bRs\.?\b)\s*(?P<prefix_amount>\d[\d,]*(?:\.\d{1,2})?)"
    r"|(?P<suffix_amount>\d[\d,]*(?:\.\d{1,2})?)\s*(?P<suffix_currency>₹|\$|\bINR\b|\bUSD\b|\brupees?\b|\bRs\.?\b)",
    re.IGNORECASE,
)
_ACTION_BATCH_SCHEMA = {
    "type": "object",
    "properties": {
        "items": {
            "type": "array",
            "maxItems": 12,
            "items": {
                "type": "object",
                "properties": {
                    "intent": {"type": "string", "enum": ["task", "task_subtask", "plan", "event", "note", "goal", "goal_activity", "roadmap_item", "study_session", "habit_create", "habit_checkin", "medicine_taken", "health", "expense", "distraction", "reflection"]},
                    "operation": {"type": "string", "enum": ["create", "update", "delete"]},
                    "target_title": {"type": "string"},
                    "changes": {"type": "object"},
                    "goal_title": {"type": "string"},
                    "activity": {"type": "string"},
                    "occurred_at": {"type": "string"},
                    "title": {"type": "string"}, "date": {"type": "string"}, "time": {"type": "string"},
                    "duration_minutes": {"type": "integer"}, "priority": {"type": "string", "enum": ["low", "normal", "high"]},
                    "category": {"type": "string"}, "medicine_name": {"type": "string"}, "habit_name": {"type": "string"},
                    "amount": {"type": "number"}, "currency": {"type": "string"}, "metric": {"type": "string"},
                    "value": {"type": "number"}, "unit": {"type": "string"}, "notes": {"type": "string"}, "cadence": {"type": "string"},
                    "summary": {"type": "string"}, "wins": {"type": "string"}, "blockers": {"type": "string"},
                    "adjustments": {"type": "string"}, "answer": {"type": "string"},
                    "period": {"type": "string", "enum": ["yearly", "quarterly", "monthly", "weekly", "daily"]},
                    "app_name": {"type": "string"}, "parent_task_title": {"type": "string"}, "parent_goal_title": {"type": "string"},
                },
                "required": ["intent"],
            },
        },
        "answer": {"type": "string"},
    },
    "required": ["items"],
}

logger = logging.getLogger("personal_space.ai.ollama")


def extract_expenses(text: str) -> tuple[list[AIActionIntent], str]:
    expenses: list[AIActionIntent] = []
    spans: list[tuple[int, int]] = []
    for match in _MONEY.finditer(text):
        currency = match.group("prefix_currency") or match.group("suffix_currency") or "INR"
        amount_text = match.group("prefix_amount") or match.group("suffix_amount")
        amount = float(amount_text.replace(",", ""))
        tail = text[match.end():]
        description = re.match(r"\s+(?:on|for|at)\s+([^,.;!?]+)", tail, re.IGNORECASE)
        end = match.end()
        title = "Expense"
        if description:
            description_text = description.group(1).strip()
            split = re.search(r"\s+(?:and|then)\s+(?=(?:i\b|we\b|took\b|had\b|ate\b|bought\b|paid\b|spent\b|need\b|remind\b|study\b|work\b))", description_text, re.IGNORECASE)
            if split:
                description_text = description_text[:split.start()]
            description_text = description_text.strip(" .")
            if description_text:
                title = description_text[:200].title()
                end += description.start(1) + (split.start() if split else len(description_text))
        lower_title = title.casefold()
        category = "food" if any(word in lower_title for word in ("lunch", "dinner", "breakfast", "coffee", "food", "snack")) else "transport" if any(word in lower_title for word in ("taxi", "uber", "bus", "train", "fuel", "travel")) else "health" if any(word in lower_title for word in ("medicine", "doctor", "pharmacy", "tablet")) else "shopping" if any(word in lower_title for word in ("shop", "clothes", "book", "gift")) else "other"
        expenses.append(AIActionIntent(intent="expense", title=title, amount=amount, currency="USD" if currency.strip() in {"$", "USD"} else "INR", category=category))
        spans.append((match.start(), end))

    remainder = text
    for start, end in reversed(spans):
        clause_start = max(remainder.rfind(".", 0, start), remainder.rfind(",", 0, start), remainder.rfind(";", 0, start)) + 1
        remainder = remainder[:clause_start] + remainder[end:]
    remainder = re.sub(r"\b(?:i\s+)?(?:spent|paid|bought)\b", "", remainder, flags=re.IGNORECASE)
    remainder = re.sub(r"^\s*(?:(?:and|then|also)\s+|[,;:.!?]\s*)+", "", remainder, flags=re.IGNORECASE)
    remainder = re.sub(r"\s+", " ", remainder).strip(" ,;:.!?-")
    return expenses, remainder


class OllamaService:
    def __init__(self, base_url: str | None = None, model: str | None = None):
        self.base_url = (base_url or settings.ollama_base_url).rstrip("/")
        self.model = model or settings.ollama_model

    @property
    def reasoning_model(self) -> str:
        return settings.ollama_reasoning_model or self.model

    async def json_chat(
        self,
        system: str,
        user: str,
        schema: dict,
        *,
        reasoning: bool = False,
        max_tokens: int = 420,
    ) -> dict:
        """Ask a local model for structured output; callers validate every field."""
        payload = {
            "model": self.reasoning_model if reasoning else self.model,
            "messages": [{"role": "system", "content": system}, {"role": "user", "content": user}],
            "stream": False,
            "format": schema,
            "keep_alive": "10m",
            "options": {"temperature": 0.1, "top_p": 0.85, "num_ctx": 4096, "num_predict": max_tokens},
        }
        started = time.perf_counter()
        try:
            async with httpx.AsyncClient(timeout=settings.ollama_request_timeout_seconds) as client:
                response = await client.post(f"{self.base_url}/api/chat", json=payload)
                response.raise_for_status()
        finally:
            logger.info(
                "Ollama structured chat model=%s reasoning=%s elapsed_ms=%d",
                payload["model"], reasoning, round((time.perf_counter() - started) * 1000),
            )
        raw = response.json().get("message", {}).get("content", "")
        return json.loads(raw)

    def build_context(self, db: Session, day: date, max_records: int = 50) -> str:
        summary = daily_summary(db, day)
        start, end = day_bounds(day)
        events = db.scalars(
            select(Event).where(Event.start_at >= start, Event.start_at < end, Event.deleted.is_(False)).order_by(Event.start_at).limit(max_records)
        ).all()
        plans = db.scalars(select(Plan).order_by(Plan.planned_start.desc()).limit(max_records)).all()
        tasks = db.scalars(select(Task).where(Task.status != "completed").order_by(Task.updated_at.desc()).limit(max_records)).all()
        habits = db.scalars(select(Habit).where(Habit.active.is_(True)).order_by(Habit.name).limit(max_records)).all()
        routines = db.scalars(select(Routine).where(Routine.active.is_(True)).order_by(Routine.name).limit(max_records)).all()
        medicines = db.scalars(select(MedicineRecord).order_by(MedicineRecord.updated_at.desc()).limit(max_records)).all()
        lines = [f"Daily summary: {summary}", "Recent events:"]
        lines.extend(f"- {e.start_at.isoformat()} | {e.category} | {e.title} | {e.duration_minutes or 0} min" for e in events[:max_records])
        lines.append("Plans:")
        lines.extend(f"- {p.planned_start.isoformat()} | {p.title} | {p.planned_minutes or 0} min" for p in plans[:max_records])
        lines.append("Unfinished tasks:")
        lines.extend(f"- {t.title} | {t.priority} | due {t.due_at.isoformat() if t.due_at else 'none'}" for t in tasks[:max_records])
        lines.append("Active habits:")
        lines.extend(f"- {habit.name} | {habit.cadence}" for habit in habits[:max_records])
        lines.append("Active routines:")
        lines.extend(f"- {routine.name} | {routine.cadence} | {routine.start_time or 'time not set'}" for routine in routines[:max_records])
        lines.append("Known medication names (local context; never infer medication advice):")
        lines.extend(f"- {medicine.medicine_name} | {medicine.dose or 'dose not recorded'}" for medicine in medicines[:max_records])
        return "\n".join(lines)

    def build_interpret_context(self, db: Session) -> str:
        habits = db.scalars(select(Habit.name).where(Habit.active.is_(True)).order_by(Habit.name).limit(20)).all()
        tasks = db.scalars(select(Task.title).order_by(Task.updated_at.desc()).limit(20)).all()
        goals = db.scalars(select(Goal.title).order_by(Goal.created_at.desc()).limit(20)).all()
        notes = db.scalars(select(Note.title).order_by(Note.updated_at.desc()).limit(20)).all()
        events = db.scalars(select(Event.title).where(Event.deleted.is_(False)).order_by(Event.start_at.desc()).limit(20)).all()
        lines = []
        if habits: lines.append(f"Known active habits: {', '.join(habits)}")
        if tasks: lines.append(f"Existing task titles (JSON): {json.dumps(tasks, ensure_ascii=False)}")
        if goals: lines.append(f"Existing goal titles (JSON): {json.dumps(goals, ensure_ascii=False)}")
        if notes: lines.append(f"Existing note titles: {', '.join(notes)}")
        if events: lines.append(f"Existing event titles: {', '.join(events)}")
        return "\n".join(lines)

    async def ask(self, question: str, context: str) -> str:
        system = (
            "You are the Personal Space local assistant. Use only the supplied personal-data context. "
            "Do not diagnose, infer sensitive medical conditions, or invent missing facts. "
            "For health-related observations, remain descriptive. If context is insufficient, say so. "
            "Help organize, summarize, and plan; the user makes final decisions."
        )
        payload = {
            "model": self.model,
            "stream": False,
            "system": system,
            "prompt": f"PERSONAL DATA CONTEXT:\n{context}\n\nUSER QUESTION:\n{question}",
        }
        async with httpx.AsyncClient(timeout=120) as client:
            response = await client.post(f"{self.base_url}/api/generate", json=payload)
            response.raise_for_status()
            return response.json().get("response", "")

    async def plan_tomorrow(self, context: str) -> str:
        prompt = (
            "Create a realistic draft plan for tomorrow from the supplied Personal Space data. "
            "Prefer achievable capacity based on recent actual behavior. Return a concise schedule "
            "with priorities and planned minutes. Do not invent appointments or medical advice. "
            "This is a draft requiring user approval.\n\n" + context
        )
        return await self.ask(prompt, context)

    async def interpret(self, question: str, context: str, local_date: str, local_time: str) -> dict:
        expenses, remainder = extract_expenses(question)
        batch = AIActionBatch()
        known_goals = []
        for line in context.splitlines():
            prefix = "Existing goal titles (JSON): "
            if line.startswith(prefix):
                known_goals = json.loads(line[len(prefix):])
                break
        # A direct request to create a goal should never be misread as progress
        # against a goal that does not exist yet. Handle this common, structured
        # command locally so it is immediate and independent of model wording.
        new_goal = self._requested_goal(remainder, local_date)
        if new_goal:
            batch.items.append(new_goal)
        elif self._is_plain_question(remainder):
            batch.answer = "I can help organize goals, tasks, notes, plans, events, habits, and daily progress. Tell me what you want to create or update."
        goal_activity = self._reported_goal_activity(remainder, known_goals)
        if not batch.items and goal_activity:
            batch.items.append(goal_activity)
        elif not batch.items:
            known_tasks = []
            for line in context.splitlines():
                prefix = "Existing task titles (JSON): "
                if line.startswith(prefix):
                    known_tasks = json.loads(line[len(prefix):])
                    break
            task_update = self._reported_task_update(remainder, known_tasks)
            if task_update:
                batch.items.append(task_update)
        if not batch.items and not batch.answer and remainder:
            system = (
                'Extract every distinct record. Return exactly JSON shaped like {"items":[{"intent":"medicine_taken",'
                '"medicine_name":"cold tablet"}]}. Use the schema field names. Supported intents: task, plan, event, note, '
                'task_subtask, goal, goal_activity, habit_create, habit_checkin, medicine_taken, health, expense, distraction, reflection. Split one sentence into multiple items. '
                'For an explicit request to modify or delete an existing task, goal, note, or event, set operation to update or delete, '
                'set intent to that record type, and set target_title to its exact existing title from context. For updates, put only changed fields '
                'in changes: task supports title, description, due_at (ISO datetime), status, priority, planned_minutes; goal supports title, period, '
                'target_date (YYYY-MM-DD), description, status; note supports title, body; event supports title, category, start_at (ISO datetime), '
                'duration_minutes, status, notes. Never use IDs invented by the model. If the exact target is missing or unclear, do not propose a mutation; '
                'ask the user to clarify in answer. '
                'A new to-do is task; a completion or status change to an existing task is a task update with changes.status pending, in_progress, or completed. '
                'A goal activity/check-in is goal_activity with exact goal_title, activity description, local date/time, and duration_minutes when stated. '
                'For a user reporting something they already did that is not an explicit task completion or goal activity, create a logged event with its '
                'best category (study, work, personal, health, etc.), accurate date/time, duration, and descriptive title. Do not require the user to say timeline. '
                'Timed future work/study is a plan; an appointment/reminder is an event; explicit taken medicine is medicine_taken; '
                'new habit is habit_create; known habit completion is habit_checkin; a child action under an existing task is task_subtask; '
                'a goal includes a period; use quarterly for a goal that spans about three months. distraction includes app_name, category, and duration_minutes. Use a known parent task title when available. '
                'If the user asks for N tasks/goals/actions, return exactly N distinct action items and preserve each supplied title/details. If N task titles are not provided, '
                'return N generic tasks titled "Task 1", "Task 2", etc. Never collapse a numbered multi-item request into one item. '
                'For questions use items=[] and answer="...". '
                'Resolve relative dates from local date/time. Use date only as YYYY-MM-DD and time only as HH:MM, never a full timestamp in either field. '
                'Omit unstated fields. Never invent details or medical advice. Do not duplicate extracted expenses.'
            )
            user = f"Local date/time: {local_date} {local_time}\n{context}\nRequest: {remainder}"
            payload = {
                "model": self.model,
                "messages": [{"role": "system", "content": system}, {"role": "user", "content": user}],
                "stream": False,
                "format": _ACTION_BATCH_SCHEMA,
                "keep_alive": "10m",
                "options": {"temperature": 0, "top_p": 0.8, "num_ctx": 4096, "num_predict": 600},
            }
            started = time.perf_counter()
            try:
                # An action proposal is still only a proposal, so it must not
                # make the UI wait longer than the orchestrator's model budget.
                async with httpx.AsyncClient(timeout=settings.ollama_request_timeout_seconds) as client:
                    response = await client.post(f"{self.base_url}/api/chat", json=payload)
                    response.raise_for_status()
                    raw = response.json().get("message", {}).get("content", "")
            finally:
                logger.info(
                    "Ollama action interpretation model=%s elapsed_ms=%d",
                    self.model, round((time.perf_counter() - started) * 1000),
                )
            try:
                response_data = json.loads(raw)
                for item_data in response_data.get("items", []):
                    action_date = item_data.get("date")
                    if isinstance(action_date, str) and "T" in action_date:
                        timestamp = datetime.fromisoformat(action_date.replace("Z", "+00:00"))
                        item_data["date"] = timestamp.date().isoformat()
                        if not item_data.get("time"):
                            item_data["time"] = timestamp.strftime("%H:%M")
                    action_time = item_data.get("time")
                    if isinstance(action_time, str) and "T" in action_time:
                        timestamp = datetime.fromisoformat(action_time.replace("Z", "+00:00"))
                        item_data["time"] = timestamp.strftime("%H:%M")
                batch = AIActionBatch.model_validate(response_data)
            except (json.JSONDecodeError, ValidationError) as exc:
                raise ValueError("Local AI returned an invalid action batch") from exc

        actions = [item for item in batch.items if item.intent not in {"question", "none"}]
        invalid_goal_activity = [
            item for item in actions
            if item.intent == "goal_activity"
            and not any((item.goal_title or "").casefold() == title.casefold() for title in known_goals)
        ]
        if invalid_goal_activity:
            actions = [item for item in actions if item not in invalid_goal_activity]
            if not actions:
                requested_name = invalid_goal_activity[0].goal_title or "that goal"
                batch.answer = f"I could not find an existing goal named '{requested_name}'. Ask me to create it first, or use its exact existing title."
        task_count_match = re.search(
            r"\b(?:add|create|make)\s+(?P<count>\d+|one|two|three|four|five|six|seven|eight|nine|ten)\s+tasks?\b",
            remainder,
            re.IGNORECASE,
        )
        if task_count_match:
            number_words = {
                "one": 1, "two": 2, "three": 3, "four": 4, "five": 5,
                "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
            }
            requested = number_words.get(
                task_count_match.group("count").casefold(),
                int(task_count_match.group("count")) if task_count_match.group("count").isdigit() else 0,
            )
            if 1 <= requested <= 12:
                task_actions = [item for item in actions if item.intent == "task" and item.operation == "create"]
                other_actions = [item for item in actions if item not in task_actions]
                explicit_list = re.search(
                    r"\btasks?\s*:\s*(?P<items>.+)$",
                    remainder,
                    re.IGNORECASE,
                )
                if explicit_list:
                    titles = [
                        part.strip(" .!?")
                        for part in re.split(
                            r"\s*(?:,|;|\band\b|\bthen\b)\s*",
                            explicit_list.group("items"),
                            flags=re.IGNORECASE,
                        )
                        if part.strip(" .!?")
                    ]
                    if len(titles) >= requested:
                        task_actions = [
                            AIActionIntent(intent="task", title=title[:200])
                            for title in titles[:requested]
                        ]
                task_actions = task_actions[:requested]
                while len(task_actions) < requested:
                    index = len(task_actions) + 1
                    task_actions.append(AIActionIntent(intent="task", title=f"Task {index}"))
                actions = [*task_actions, *other_actions]
        combined = [*expenses, *actions]
        answer = batch.answer or next((item.answer for item in batch.items if item.answer), None)
        if combined:
            primary = combined[0].model_dump()
            intent = primary["intent"]
        else:
            intent = "question" if answer else "none"
            primary = {"intent": intent}
        return {
            **primary,
            "intent": intent,
            "answer": answer,
            "items": [item.model_dump() for item in combined],
        }

    @staticmethod
    def _is_plain_question(text: str) -> bool:
        normalized = text.strip().casefold()
        return bool(re.match(r"^(?:hi|hello|hey)\b", normalized) or re.match(
            r"^(?:what|which|how|why|when|where|who|can you|could you|do you)\b",
            normalized,
        ))

    @staticmethod
    def _requested_goal(text: str, local_date: str) -> AIActionIntent | None:
        normalized = text.casefold()
        if not re.search(r"\b(?:create|add|make|set)\b.*\bgoal\b", normalized):
            return None
        months = re.search(
            r"\b(?:in|within|over|for)\s+(?:the\s+)?(?:next\s+)?(?P<count>\d+|one|two|three|four|five|six)\s+months?\b",
            normalized,
        )
        # Also accept natural phrasing such as “create a 3 month DSA goal”.
        prefix_months = re.search(
            r"\b(?P<count>\d+|one|two|three|four|five|six)\s*[- ]?months?\b",
            normalized,
        )
        word_values = {"one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6}
        count = 3
        duration = months or prefix_months
        if duration:
            raw_count = duration.group("count")
            count = int(raw_count) if raw_count.isdigit() else word_values[raw_count]
        if count != 3:
            return None
        match = re.search(
            r"\b(?:complete|finish|study(?:ing)?|learn(?:ing)?)\s+(?P<title>[a-z0-9][a-z0-9 +#.&-]{1,80}?)(?:\s+(?:in|within|over|for)\b|$)",
            normalized,
        )
        title = match.group("title").strip(" .,:;!") if match else ""
        if not title and prefix_months:
            after_duration = normalized[prefix_months.end():]
            title_match = re.match(
                r"\s+(?P<title>[a-z0-9][a-z0-9 +#.&-]{1,80}?)\s+goal\b(?P<suffix>.*)$",
                after_duration,
            )
            if title_match:
                title = title_match.group("title").strip(" .,:;!")
                suffix = title_match.group("suffix").strip(" .,:;!")
                if suffix.startswith("with "):
                    title = f"{title} {suffix}"
        title = re.sub(r"^(?:studying|study|learning|learn)\s+", "", title, flags=re.IGNORECASE)
        if not title:
            return None
        display_title = re.sub(r"\bdsa\b", "DSA", title, flags=re.IGNORECASE)
        display_title = re.sub(r"\bjava\b", "JAVA", display_title, flags=re.IGNORECASE)
        start = date.fromisoformat(local_date)
        month_index = start.month - 1 + count
        target_year = start.year + month_index // 12
        target_month = month_index % 12 + 1
        # Keep the date valid for shorter target months.
        import calendar
        target_day = min(start.day, calendar.monthrange(target_year, target_month)[1])
        return AIActionIntent(
            intent="goal",
            title=f"Complete {display_title}",
            period="quarterly",
            date=date(target_year, target_month, target_day).isoformat(),
            notes="Created from your three-month goal request.",
        )

    def _reported_goal_activity(
        self,
        question: str,
        goal_titles: list[str],
    ) -> AIActionIntent | None:
        normalized = question.casefold()
        goal_title = next(
            (title for title in goal_titles if title.casefold() in normalized),
            None,
        )
        if not goal_title:
            return None
        if re.search(
            r"\b(update|change|rename|delete|pause|resume|mark .*complete|complete the goal)\b",
            normalized,
        ):
            return None
        if re.search(r"\b(want to|plan to|will|tomorrow|next week)\b", normalized):
            return None
        activity_verbs = (
            r"\b(read|studied|study|practiced|practise|worked|worked out|walked|ran|"
            r"exercised|wrote|built|made progress|did|spent|meditated|learned|reviewed)\b"
        )
        if not re.search(activity_verbs, normalized):
            return None
        duration = re.search(
            r"\b(?P<minutes>\d{1,3})\s*(?:minutes?|mins?)\b"
            r"|\b(?P<hours>\d{1,2}(?:\.\d+)?)\s*(?:hours?|hrs?)\b",
            normalized,
        )
        duration_minutes = 0
        if duration:
            if duration.group("minutes"):
                duration_minutes = int(duration.group("minutes"))
            else:
                duration_minutes = round(float(duration.group("hours")) * 60)
        category = "goal"
        if re.search(r"\b(read|reading|book|chapter)\b", normalized):
            category = "reading"
        elif re.search(r"\b(walk|ran|run|workout|exercise|gym)\b", normalized):
            category = "exercise"
        elif re.search(r"\b(study|studied|learn|review|practice|practiced|code|coding)\b", normalized):
            category = "study"
        return AIActionIntent(
            intent="goal_activity",
            goal_title=goal_title,
            activity=question[:2000],
            duration_minutes=duration_minutes,
            category=category,
        )

    def _reported_task_update(
        self,
        question: str,
        task_titles: list[str],
    ) -> AIActionIntent | None:
        normalized = question.casefold()
        task_title = next(
            (title for title in task_titles if title.casefold() in normalized),
            None,
        )
        if not task_title:
            return None
        completed = re.search(
            r"\b(completed|finished|done with|checked off|ticked off|marked complete)\b",
            normalized,
        )
        reopened = re.search(r"\b(reopen|reopened|put back|mark pending)\b", normalized)
        if not completed and not reopened:
            return None
        return AIActionIntent(
            intent="task",
            operation="update",
            target_title=task_title,
            changes={"status": "pending" if reopened else "completed"},
        )
