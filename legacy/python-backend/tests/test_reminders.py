from datetime import datetime, timedelta, timezone


HEADERS = {"X-API-Key": "test-key"}


def test_one_time_reminder_can_be_dismissed(client):
    created = client.post(
        "/api/v1/reminders",
        headers=HEADERS,
        json={"title": "Review circuits", "remind_at": datetime.now(timezone.utc).isoformat()},
    )
    assert created.status_code == 200
    assert created.json()["remind_at"].endswith(("+00:00", "Z"))
    reminder_id = created.json()["id"]

    dismissed = client.post(f"/api/v1/reminders/{reminder_id}/dismiss", headers=HEADERS)
    assert dismissed.status_code == 200
    assert dismissed.json()["enabled"] is False


def test_recurring_reminder_moves_to_a_future_occurrence(client):
    due = datetime.now(timezone.utc) - timedelta(minutes=5)
    created = client.post(
        "/api/v1/reminders",
        headers=HEADERS,
        json={"title": "Daily review", "remind_at": due.isoformat(), "recurrence": "daily"},
    )
    reminder_id = created.json()["id"]

    dismissed = client.post(f"/api/v1/reminders/{reminder_id}/dismiss", headers=HEADERS)
    next_occurrence = datetime.fromisoformat(dismissed.json()["remind_at"])
    if next_occurrence.tzinfo is None:
        next_occurrence = next_occurrence.replace(tzinfo=timezone.utc)
    assert next_occurrence > datetime.now(timezone.utc)
    assert dismissed.json()["enabled"] is True


def test_reminder_can_be_snoozed(client):
    created = client.post(
        "/api/v1/reminders",
        headers=HEADERS,
        json={"title": "Study break", "remind_at": datetime.now(timezone.utc).isoformat(), "enabled": False},
    )
    reminder_id = created.json()["id"]

    snoozed = client.post(f"/api/v1/reminders/{reminder_id}/snooze?minutes=10", headers=HEADERS)
    remind_at = datetime.fromisoformat(snoozed.json()["remind_at"])
    if remind_at.tzinfo is None:
        remind_at = remind_at.replace(tzinfo=timezone.utc)
    assert snoozed.json()["enabled"] is True
    assert datetime.now(timezone.utc) + timedelta(minutes=9) < remind_at < datetime.now(timezone.utc) + timedelta(minutes=11)
