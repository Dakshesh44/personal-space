from datetime import date


def auth():
    return {"X-API-Key": "test-key"}


def test_ai_mutations_are_rejected_without_confirmation(client):
    payload = {
        "local_date": date.today().isoformat(), "local_time": "09:00", "confirmed": False,
        "items": [{"intent": "task", "title": "Unsafe task"}],
    }
    response = client.post("/api/v1/ai/apply", headers=auth(), json=payload)
    assert response.status_code == 409
    assert client.get("/api/v1/tasks", headers=auth()).json() == []


def test_weekly_report_includes_accountability_metrics(client):
    response = client.get("/api/v1/analytics/weekly/2026-09-21", headers=auth())
    assert response.status_code == 200
    report = response.json()
    assert report["roadmap_delay_items"] == 0
    assert report["postponed_actions"] == 0
    assert report["neglected_roadmaps"] == 0
