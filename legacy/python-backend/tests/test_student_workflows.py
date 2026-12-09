from datetime import datetime, timedelta, timezone


HEADERS = {"X-API-Key": "test-key"}


def test_weekly_class_event_keeps_recurrence(client):
    start = datetime.now(timezone.utc).replace(second=0, microsecond=0)
    end = start + timedelta(hours=1)
    response = client.post(
        "/api/v1/events",
        headers=HEADERS,
        json={
            "title": "Signals and Systems",
            "category": "lecture",
            "start_at": start.isoformat(),
            "end_at": end.isoformat(),
            "recurrence": "weekly",
        },
    )
    assert response.status_code == 200
    assert response.json()["recurrence"] == "weekly"


def test_focus_session_adds_time_to_linked_task(client):
    task_response = client.post(
        "/api/v1/tasks",
        headers=HEADERS,
        json={"title": "Finish lab report", "planned_minutes": 90},
    )
    task_id = task_response.json()["id"]
    now = datetime.now(timezone.utc)
    session = client.post(
        "/api/v1/focus/sessions",
        headers=HEADERS,
        json={
            "subject": "Lab report",
            "started_at": now.isoformat(),
            "ended_at": (now + timedelta(minutes=25)).isoformat(),
            "duration_minutes": 25,
            "task_id": task_id,
        },
    )
    assert session.status_code == 200
    assert session.json()["task_id"] == task_id
    refreshed_tasks = client.get("/api/v1/tasks", headers=HEADERS)
    updated = next(task for task in refreshed_tasks.json() if task["id"] == task_id)
    assert updated["actual_minutes"] == 25


def test_screen_time_history_can_be_cleared(client):
    response = client.post(
        "/api/v1/distractions",
        headers=HEADERS,
        json={
            "app_name": "msedge.exe",
            "category": "video",
            "started_at": datetime.now(timezone.utc).isoformat(),
            "duration_minutes": 5,
            "notes": "YouTube",
        },
    )
    assert response.status_code == 200
    cleared = client.delete("/api/v1/distractions", headers=HEADERS)
    assert cleared.json()["deleted"] == 1
    assert client.get("/api/v1/distractions", headers=HEADERS).json() == []
