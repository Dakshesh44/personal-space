import asyncio
import json
from datetime import datetime, timedelta, timezone

from app.services.ollama import OllamaService, extract_expenses


def auth(): return {"X-API-Key": "test-key"}


def test_api_rejects_missing_key(client):
    response = client.get("/api/v1/health")
    assert response.status_code == 401


def test_health_and_event(client):
    assert client.get("/api/v1/health", headers=auth()).json()["status"] == "ok"
    ready = client.get("/api/v1/health/ready", headers=auth())
    assert ready.status_code == 200
    assert ready.json()["database"] == "ok"
    r = client.post("/api/v1/events", headers=auth(), json={
        "title": "DSA", "category": "study", "start_at": datetime.now(timezone.utc).isoformat(), "duration_minutes": 45,
    })
    assert r.status_code == 200
    assert r.json()["title"] == "DSA"


def test_database_readiness_requires_api_key(client):
    response = client.get("/api/v1/health/ready")
    assert response.status_code == 401


def test_task_completion(client):
    r = client.post("/api/v1/tasks", headers=auth(), json={"title": "Ship core", "planned_minutes": 60})
    task = r.json()
    r = client.patch(f"/api/v1/tasks/{task['id']}", headers=auth(), json={"status": "completed", "actual_minutes": 50})
    assert r.status_code == 200
    assert r.json()["status"] == "completed"
    events = client.get("/api/v1/events", headers=auth()).json()
    assert any(event["title"] == "Completed task: Ship core" for event in events)


def test_task_can_be_cancelled_and_remains_listable(client):
    headers = auth()
    created = client.post(
        "/api/v1/tasks",
        headers=headers,
        json={"title": "Cancelled item", "due_at": "2026-10-05T23:59:00+05:30"},
    )
    assert created.status_code == 200, created.text
    task_id = created.json()["id"]
    assert created.json()["due_at"].startswith("2026-10-05T23:59:00")

    updated = client.patch(
        f"/api/v1/tasks/{task_id}",
        headers=headers,
        json={"status": "cancelled"},
    )
    assert updated.status_code == 200, updated.text
    assert updated.json()["status"] == "cancelled"
    repeated = client.patch(
        f"/api/v1/tasks/{task_id}",
        headers=headers,
        json={"status": "cancelled"},
    )
    assert repeated.status_code == 200
    listed = client.get("/api/v1/tasks", headers=headers)
    assert any(task["id"] == task_id and task["status"] == "cancelled" for task in listed.json())
    events = client.get("/api/v1/events", headers=headers).json()
    assert sum(
        event["title"] == "Cancelled task: Cancelled item"
        for event in events
    ) == 1


def test_event_update_and_soft_delete(client):
    r = client.post("/api/v1/events", headers=auth(), json={
        "title": "Draft", "start_at": datetime.now(timezone.utc).isoformat(),
    })
    event = r.json()
    r = client.patch(f"/api/v1/events/{event['id']}", headers=auth(), json={"title": "Final"})
    assert r.status_code == 200
    assert r.json()["title"] == "Final"

    r = client.delete(f"/api/v1/events/{event['id']}", headers=auth())
    assert r.status_code == 200
    listed = client.get("/api/v1/events", headers=auth()).json()
    assert all(item["id"] != event["id"] for item in listed)


def test_plan_list_update_and_delete(client):
    response = client.post("/api/v1/plans", headers=auth(), json={
        "title": "Study", "planned_start": datetime.now(timezone.utc).isoformat(), "planned_minutes": 60,
    })
    assert response.status_code == 200
    plan_id = response.json()["id"]

    listed = client.get("/api/v1/plans", headers=auth())
    assert listed.status_code == 200
    assert any(plan["id"] == plan_id for plan in listed.json())

    updated = client.patch(f"/api/v1/plans/{plan_id}", headers=auth(), json={"title": "Focused study"})
    assert updated.status_code == 200
    assert updated.json()["title"] == "Focused study"

    deleted = client.delete(f"/api/v1/plans/{plan_id}", headers=auth())
    assert deleted.status_code == 200
    assert deleted.json()["deleted"] is True
    assert all(plan["id"] != plan_id for plan in client.get("/api/v1/plans", headers=auth()).json())


def test_ai_interpret_returns_validated_local_action(client, monkeypatch):
    async def interpret(self, question, context, local_date, local_time):
        assert question == "I need to study 2 hours tomorrow"
        assert local_date == "2026-09-27"
        assert context == ""
        return {
            "intent": "plan",
            "title": "Study",
            "date": "2026-09-28",
            "time": "09:00",
            "duration_minutes": 120,
            "category": "study",
        }

    monkeypatch.setattr(OllamaService, "interpret", interpret)
    response = client.post("/api/v1/ai/interpret", headers=auth(), json={
        "question": "I need to study 2 hours tomorrow",
        "local_date": "2026-09-27",
        "local_time": "10:30",
    })
    assert response.status_code == 200
    assert response.json()["intent"] == "plan"
    assert response.json()["duration_minutes"] == 120


def test_ai_interpret_preserves_multiple_requested_tasks(monkeypatch):
    service = OllamaService(base_url="http://ollama", model="test-model")

    class FakeResponse:
        def raise_for_status(self):
            pass

        def json(self):
            return {
                "message": {
                    "content": json.dumps({
                        "items": [{"intent": "task", "title": "Buy groceries"}],
                    }),
                },
            }

    class FakeClient:
        def __init__(self, **kwargs):
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *args):
            return None

        async def post(self, url, json):
            return FakeResponse()

    monkeypatch.setattr("app.services.ollama.httpx.AsyncClient", FakeClient)
    result = asyncio.run(
        service.interpret(
            "add 2 tasks",
            "",
            "2026-10-03",
            "12:00",
        )
    )
    assert [item["title"] for item in result["items"]] == ["Buy groceries", "Task 2"]
    titled = asyncio.run(
        service.interpret(
            "add 2 tasks: buy groceries and call the dentist",
            "",
            "2026-10-03",
            "12:00",
        )
    )
    assert [item["title"] for item in titled["items"]] == [
        "buy groceries",
        "call the dentist",
    ]


def test_ai_apply_saves_all_task_actions_and_timeline_entries(client):
    response = client.post(
        "/api/v1/ai/apply",
        headers=auth(),
        json={
            "local_date": "2026-10-03",
            "local_time": "12:00",
            "confirmed": True,
            "items": [
                {"intent": "task", "title": "Buy groceries"},
                {"intent": "task", "title": "Call the dentist"},
            ],
        },
    )
    assert response.status_code == 200, response.text
    assert response.json()["saved"] == 2
    tasks = client.get("/api/v1/tasks", headers=auth()).json()
    assert {task["title"] for task in tasks} == {"Buy groceries", "Call the dentist"}
    events = client.get("/api/v1/events", headers=auth()).json()
    assert sum(event["category"] == "task" for event in events) == 2


def test_ai_understands_goal_activity_without_timeline_command():
    result = asyncio.run(
        OllamaService().interpret(
            "I read two chapters for Daily reading for 25 minutes",
            'Existing goal titles (JSON): ["Daily reading"]',
            "2026-10-03",
            "12:00",
        )
    )
    assert len(result["items"]) == 1
    action = result["items"][0]
    assert action["intent"] == "goal_activity"
    assert action["goal_title"] == "Daily reading"
    assert action["duration_minutes"] == 25
    assert action["category"] == "reading"


def test_ai_understands_task_completion_without_special_command():
    result = asyncio.run(
        OllamaService().interpret(
            "I finished the task Draft report",
            'Existing task titles (JSON): ["Draft report"]',
            "2026-10-03",
            "12:00",
        )
    )
    assert len(result["items"]) == 1
    action = result["items"][0]
    assert action["intent"] == "task"
    assert action["operation"] == "update"
    assert action["target_title"] == "Draft report"
    assert action["changes"] == {"status": "completed"}


def test_ai_creates_a_three_month_goal_without_misreading_it_as_activity():
    result = asyncio.run(
        OllamaService().interpret(
            "Create a goal: I have to complete studying DSA in 3 months",
            "",
            "2026-10-03",
            "12:00",
        )
    )
    assert len(result["items"]) == 1
    action = result["items"][0]
    assert action["intent"] == "goal"
    assert action["title"] == "Complete DSA"
    assert action["period"] == "quarterly"
    assert action["date"] == "2027-01-03"


def test_ai_creates_a_goal_when_duration_precedes_goal_name():
    result = asyncio.run(
        OllamaService().interpret(
            "create a 3 month DSA goal with JAVA",
            "",
            "2026-10-03",
            "12:00",
        )
    )
    assert len(result["items"]) == 1
    action = result["items"][0]
    assert action["intent"] == "goal"
    assert action["title"] == "Complete DSA with JAVA"
    assert action["period"] == "quarterly"


def test_ai_answers_plain_questions_without_proposing_changes():
    result = asyncio.run(
        OllamaService().interpret(
            "What all can you do?",
            "",
            "2026-10-03",
            "12:00",
        )
    )
    assert result["items"] == []
    assert result["answer"]


def test_expense_fast_path_and_mixed_intent_use_one_model_call(monkeypatch):
    service = OllamaService(base_url="http://ollama", model="test-model")
    expenses, remainder = extract_expenses("I spent \u20b9500 on lunch and took a cold tablet")
    assert [(item.title, item.amount, item.category) for item in expenses] == [("Lunch", 500, "food")]
    assert remainder == "took a cold tablet"

    class NoCallClient:
        def __init__(self, **kwargs):
            raise AssertionError("expense-only input should not call Ollama")

    monkeypatch.setattr("app.services.ollama.httpx.AsyncClient", NoCallClient)
    fast_result = asyncio.run(service.interpret("Spent \u20b9500 on lunch.", "", "2026-09-29", "12:00"))
    assert len(fast_result["items"]) == 1
    assert fast_result["items"][0]["intent"] == "expense"

    class FakeResponse:
        def raise_for_status(self):
            pass

        def json(self):
            return {"message": {"content": json.dumps({"items": [{"intent": "medicine_taken", "medicine_name": "cold tablet"}]})}}

    class FakeClient:
        calls = []

        def __init__(self, **kwargs):
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *args):
            return None

        async def post(self, url, json):
            self.calls.append((url, json))
            return FakeResponse()

    monkeypatch.setattr("app.services.ollama.httpx.AsyncClient", FakeClient)
    result = asyncio.run(service.interpret("I spent \u20b9500 on lunch and took a cold tablet", "", "2026-09-29", "12:00"))
    assert len(FakeClient.calls) == 1
    assert FakeClient.calls[0][1]["options"]["temperature"] == 0
    assert [item["intent"] for item in result["items"]] == ["expense", "medicine_taken"]


def test_ai_apply_saves_mixed_batch_and_rolls_back_invalid_batch(client):
    headers = auth()
    base = {"local_date": "2026-09-29", "local_time": "12:00", "confirmed": True}
    response = client.post("/api/v1/ai/apply", headers=headers, json={**base, "items": [
        {"intent": "expense", "title": "Lunch", "amount": 500, "currency": "INR", "category": "food"},
        {"intent": "medicine_taken", "medicine_name": "cold tablet"},
    ]})
    assert response.status_code == 200
    assert response.json()["saved"] == 2
    assert client.get("/api/v1/expenses", headers=headers).json()[0]["amount"] == 500
    assert client.get("/api/v1/medicine", headers=headers).json()[0]["medicine_name"] == "cold tablet"
    lunch_results = client.get("/api/v1/search?q=Lunch", headers=headers).json()
    assert any(result["type"] == "expense" for result in lunch_results)
    assert "expenses" in client.get("/api/v1/export", headers=headers).json()["data"]

    failed = client.post("/api/v1/ai/apply", headers=headers, json={**base, "items": [
        {"intent": "expense", "title": "Taxi", "amount": 200},
        {"intent": "habit_checkin", "habit_name": "missing habit"},
    ]})
    assert failed.status_code == 422
    expenses = client.get("/api/v1/expenses", headers=headers).json()
    assert [item["title"] for item in expenses] == ["Lunch"]


def test_ai_apply_updates_and_deletes_visible_app_records(client):
    headers = auth()
    task = client.post("/api/v1/tasks", headers=headers, json={"title": "Draft report"}).json()
    goal = client.post(
        "/api/v1/goals",
        headers=headers,
        json={"title": "Read daily", "period": "weekly"},
    ).json()
    note = client.post(
        "/api/v1/notes",
        headers=headers,
        json={"title": "Ideas", "body": "Initial thoughts"},
    ).json()
    event = client.post(
        "/api/v1/events",
        headers=headers,
        json={"title": "Team sync", "start_at": "2026-09-29T14:00:00Z"},
    ).json()
    event_id = event["id"]
    base = {"local_date": "2026-09-29", "local_time": "12:00", "confirmed": True}

    updated = client.post("/api/v1/ai/apply", headers=headers, json={**base, "items": [
        {
            "intent": "task",
            "operation": "update",
            "target_title": "Draft report",
            "changes": {"status": "completed", "priority": "high"},
        },
        {
            "intent": "goal",
            "operation": "update",
            "target_title": "Read daily",
            "changes": {"description": "Read before bed"},
        },
        {
            "intent": "note",
            "operation": "update",
            "target_title": "Ideas",
            "changes": {"body": "Keep a daily reading log"},
        },
        {
            "intent": "event",
            "operation": "update",
            "target_title": "Team sync",
            "changes": {"category": "work"},
        },
    ]})
    assert updated.status_code == 200
    assert updated.json()["saved"] == 4
    assert client.get("/api/v1/tasks", headers=headers).json()[0]["status"] == "completed"
    assert client.get("/api/v1/goals", headers=headers).json()[0]["description"] == "Read before bed"
    assert client.get("/api/v1/notes", headers=headers).json()[0]["body"] == "Keep a daily reading log"
    events = client.get("/api/v1/events", headers=headers).json()
    assert next(item for item in events if item["id"] == event_id)["category"] == "work"

    deleted = client.post("/api/v1/ai/apply", headers=headers, json={**base, "items": [
        {"intent": "task", "operation": "delete", "target_title": task["title"]},
        {"intent": "goal", "operation": "delete", "target_title": goal["title"]},
        {"intent": "note", "operation": "delete", "target_title": note["title"]},
        {"intent": "event", "operation": "delete", "target_title": event["title"]},
    ]})
    assert deleted.status_code == 200
    assert deleted.json()["saved"] == 4
    assert client.get("/api/v1/tasks", headers=headers).json() == []
    assert client.get("/api/v1/goals", headers=headers).json() == []
    assert client.get("/api/v1/notes", headers=headers).json() == []
    remaining_events = client.get("/api/v1/events", headers=headers).json()
    assert all(item["id"] != event_id for item in remaining_events)
    assert any(item["title"] == "Deleted task: Draft report" for item in remaining_events)


def test_ai_apply_requires_a_unique_exact_title_for_mutations(client):
    headers = auth()
    for _ in range(2):
        client.post("/api/v1/tasks", headers=headers, json={"title": "Duplicate"})
    response = client.post("/api/v1/ai/apply", headers=headers, json={
        "local_date": "2026-09-29",
        "local_time": "12:00",
        "confirmed": True,
        "items": [{
            "intent": "task",
            "operation": "delete",
            "target_title": "Duplicate",
        }],
    })
    assert response.status_code == 422
    assert "More than one task" in response.json()["detail"]
    assert len(client.get("/api/v1/tasks", headers=headers).json()) == 2


def test_goal_activities_update_daily_streak_and_timeline(client):
    headers = auth()
    goal = client.post(
        "/api/v1/goals",
        headers=headers,
        json={"title": "Daily reading", "period": "daily"},
    ).json()
    today = datetime.now().astimezone()
    today_key = today.date().isoformat()
    for activity_date in ((today.date() - timedelta(days=1)).isoformat(), today_key):
        created = client.post(
            f"/api/v1/goals/{goal['id']}/activities",
            headers=headers,
            json={
                "activity": "Read two chapters",
                "activity_date": activity_date,
                "occurred_at": today.isoformat(),
                "duration_minutes": 25,
                "category": "reading",
            },
        )
        assert created.status_code == 200, created.text
    progress = client.get(
        f"/api/v1/goals/{goal['id']}/progress?today={today_key}",
        headers=headers,
    )
    assert progress.status_code == 200
    assert progress.json()["activity_count_today"] == 1
    assert progress.json()["activity_days"] == 2
    assert progress.json()["current_streak"] == 2
    events = client.get("/api/v1/events", headers=headers).json()
    assert any(event["category"] == "reading" and "Read two chapters" in event["title"] for event in events)


def test_goal_progress_uses_callers_local_day(client):
    headers = auth()
    goal = client.post(
        "/api/v1/goals",
        headers=headers,
        json={"title": "Local timezone streak", "period": "daily"},
    ).json()
    for day in ("2026-10-02", "2026-10-03"):
        response = client.post(
            f"/api/v1/goals/{goal['id']}/activities",
            headers=headers,
            json={
                "activity": f"Progress on {day}",
                "activity_date": day,
                "occurred_at": datetime.now(timezone.utc).isoformat(),
                "duration_minutes": 10,
                "category": "goal",
            },
        )
        assert response.status_code == 200, response.text

    progress = client.get(
        f"/api/v1/goals/{goal['id']}/progress?today=2026-10-03",
        headers=headers,
    )
    assert progress.status_code == 200
    assert progress.json()["activity_count_today"] == 1
    assert progress.json()["current_streak"] == 2


def test_daily_goal_checkin_is_idempotent(client):
    headers = auth()
    goal = client.post(
        "/api/v1/goals",
        headers=headers,
        json={"title": "Daily check-in", "period": "daily"},
    ).json()
    activity_date = datetime.now().astimezone().date().isoformat()
    payload = {
        "activity": "Daily check-in",
        "activity_date": activity_date,
        "occurred_at": datetime.now(timezone.utc).isoformat(),
        "duration_minutes": 0,
        "category": "goal_checkin",
    }
    first = client.post(
        f"/api/v1/goals/{goal['id']}/activities",
        headers=headers,
        json=payload,
    )
    duplicate = client.post(
        f"/api/v1/goals/{goal['id']}/activities",
        headers=headers,
        json=payload,
    )
    assert first.status_code == duplicate.status_code == 200
    assert first.json()["id"] == duplicate.json()["id"]
    activities = client.get(
        f"/api/v1/goals/{goal['id']}/activities",
        headers=headers,
    ).json()
    assert len(activities) == 1
    events = client.get("/api/v1/events", headers=headers).json()
    checkins = [
        event
        for event in events
        if event["title"] == f"{goal['title']}: Daily check-in"
    ]
    assert len(checkins) == 1


def test_delete_goal_removes_its_progress_records(client):
    headers = auth()
    goal = client.post(
        "/api/v1/goals",
        headers=headers,
        json={"title": "Goal to remove", "period": "weekly"},
    ).json()
    created = client.post(
        f"/api/v1/goals/{goal['id']}/activities",
        headers=headers,
        json={
            "activity": "Logged progress",
            "activity_date": datetime.now().date().isoformat(),
            "occurred_at": datetime.now(timezone.utc).isoformat(),
            "duration_minutes": 10,
            "category": "goal",
        },
    )
    assert created.status_code == 200

    deleted = client.delete(f"/api/v1/goals/{goal['id']}", headers=headers)
    assert deleted.status_code == 200
    assert deleted.json()["deleted"] is True
    assert client.get(
        f"/api/v1/goals/{goal['id']}/activities",
        headers=headers,
    ).status_code == 404


def test_ai_goal_activity_records_streak_and_event(client):
    headers = auth()
    goal = client.post(
        "/api/v1/goals",
        headers=headers,
        json={"title": "Daily exercise", "period": "daily"},
    ).json()
    response = client.post(
        "/api/v1/ai/apply",
        headers=headers,
        json={
            "local_date": datetime.now().date().isoformat(),
            "local_time": datetime.now().strftime("%H:%M"),
            "confirmed": True,
            "items": [{
                "intent": "goal_activity",
                "goal_title": "Daily exercise",
                "activity": "Walked for 20 minutes",
                "duration_minutes": 20,
                "category": "exercise",
            }],
        },
    )
    assert response.status_code == 200, response.text
    assert response.json()["saved"] == 1
    progress = client.get(f"/api/v1/goals/{goal['id']}/progress", headers=headers).json()
    assert progress["activity_count_today"] == 1
    assert progress["current_streak"] == 1
    timeline = client.get("/api/v1/events", headers=headers).json()
    assert any(event["category"] == "exercise" and "Walked for 20 minutes" in event["title"] for event in timeline)


def test_focus_session_is_visible_in_timeline(client):
    started_at = datetime.now(timezone.utc)
    response = client.post(
        "/api/v1/study",
        headers=auth(),
        json={
            "subject": "Task: Finish report",
            "started_at": started_at.isoformat(),
            "ended_at": (started_at + timedelta(minutes=30)).isoformat(),
            "duration_minutes": 30,
        },
    )
    assert response.status_code == 200, response.text
    events = client.get("/api/v1/events", headers=auth()).json()
    assert any(
        event["category"] == "study"
        and event["title"] == "Focus session: Task: Finish report"
        and event["duration_minutes"] == 30
        for event in events
    )


def test_goals_subtasks_and_distraction_tracking(client):
    headers = auth()
    yearly = client.post("/api/v1/goals", headers=headers, json={"title": "Learn systems design", "period": "yearly"})
    assert yearly.status_code == 200
    monthly = client.post("/api/v1/goals", headers=headers, json={"title": "Networking basics", "period": "monthly", "parent_goal_id": yearly.json()["id"]})
    assert monthly.status_code == 200
    invalid_nesting = client.post("/api/v1/goals", headers=headers, json={"title": "Yearly child", "period": "yearly", "parent_goal_id": monthly.json()["id"]})
    assert invalid_nesting.status_code == 422

    task = client.post("/api/v1/tasks", headers=headers, json={"title": "Revise subnetting"}).json()
    subtask = client.post(f"/api/v1/tasks/{task['id']}/subtasks", headers=headers, json={"title": "Review CIDR examples"})
    assert subtask.status_code == 200
    completed = client.patch(f"/api/v1/subtasks/{subtask.json()['id']}", headers=headers, json={"status": "completed"})
    assert completed.json()["completed_at"] is not None

    now = datetime.now(timezone.utc)
    distraction = client.post("/api/v1/distractions", headers=headers, json={"app_name": "YouTube", "category": "video", "started_at": now.isoformat(), "duration_minutes": 25})
    assert distraction.status_code == 200
    daily = client.get(f"/api/v1/analytics/daily/{now.date().isoformat()}", headers=headers).json()
    assert daily["distraction_minutes"] == 25
    assert daily["distraction_by_category_minutes"] == {"video": 25}


def test_search_includes_plans_and_reflections(client):
    client.post("/api/v1/plans", headers=auth(), json={
        "title": "Focused study block", "planned_start": datetime.now(timezone.utc).isoformat(),
    })
    client.post("/api/v1/reflections", headers=auth(), json={
        "date_key": "2026-09-27", "summary": "Focused on the assignment today.",
    })

    results = client.get("/api/v1/search?q=Focused", headers=auth()).json()
    assert {result["type"] for result in results} == {"plan", "reflection"}


def test_device_registration_and_heartbeat(client):
    payload = {"id": "pixel-dev", "name": "Pixel", "platform": "android"}
    r = client.post("/api/v1/devices", headers=auth(), json=payload)
    assert r.status_code == 200
    assert r.json()["active"] is True
    r = client.post("/api/v1/devices/pixel-dev/heartbeat", headers=auth())
    assert r.status_code == 200
    assert r.json()["device_id"] == "pixel-dev"
