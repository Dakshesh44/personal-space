from datetime import datetime, timezone

from app.db.base import SessionLocal
from app.models import SyncRecord


def auth():
    return {"X-API-Key": "test-key"}


def envelope(record_id, version=1):
    return {
        "record_id": record_id,
        "operation": "upsert",
        "version": version,
        "encrypted_payload": "ciphertext",
    }


def test_sync_is_idempotent_and_monotonic(client):
    r = client.post("/api/v1/sync/push", headers=auth(), json={"device_id": "phone", "records": [envelope("abc", 1)]})
    assert r.status_code == 200
    assert r.json()["accepted"] == ["abc"]

    r = client.post("/api/v1/sync/push", headers=auth(), json={"device_id": "laptop", "records": [envelope("abc", 1)]})
    assert r.status_code == 200
    assert r.json()["rejected"][0]["reason"] == "duplicate_version"

    r = client.post("/api/v1/sync/push", headers=auth(), json={"device_id": "laptop", "records": [envelope("abc", 1)]})
    assert r.status_code == 200
    assert r.json()["rejected"][0]["reason"] == "duplicate_version"

    r = client.post("/api/v1/sync/push", headers=auth(), json={"device_id": "laptop", "records": [envelope("abc", 2)]})
    assert r.status_code == 200
    assert r.json()["accepted"] == ["abc"]


def test_sync_push_reports_accepted_versions(client):
    r = client.post(
        "/api/v1/sync/push",
        headers=auth(),
        json={"device_id": "phone", "records": [envelope("abc", 1), envelope("abc", 2)]},
    )

    assert r.status_code == 200
    assert r.json()["accepted_records"] == [
        {"record_id": "abc", "version": 1},
        {"record_id": "abc", "version": 2},
    ]


def test_sync_pull_excludes_requesting_device(client):
    client.post("/api/v1/sync/push", headers=auth(), json={"device_id": "phone", "records": [envelope("one", 1)]})
    client.post("/api/v1/sync/push", headers=auth(), json={"device_id": "laptop", "records": [envelope("two", 1)]})

    r = client.get("/api/v1/sync/pull", headers=auth(), params={"device_id": "phone"})
    assert r.status_code == 200
    assert {row["record_id"] for row in r.json()["records"]} == {"two"}


def test_sync_pull_keyset_cursor_keeps_tied_timestamps(client):
    client.post(
        "/api/v1/sync/push",
        headers=auth(),
        json={"device_id": "laptop", "records": [envelope("one"), envelope("two")]},
    )
    db = SessionLocal()
    try:
        rows = db.query(SyncRecord).filter_by(device_id="laptop").all()
        shared_time = datetime(2026, 1, 1, tzinfo=timezone.utc)
        for row in rows:
            row.created_at = shared_time
        db.commit()
    finally:
        db.close()

    first = client.get("/api/v1/sync/pull", headers=auth(), params={"device_id": "phone", "limit": 1})
    assert first.status_code == 200
    assert first.json()["has_more"] is True

    second = client.get(
        "/api/v1/sync/pull",
        headers=auth(),
        params={
            "device_id": "phone",
            "limit": 1,
            "after": first.json()["next_after"],
            "after_id": first.json()["next_after_id"],
        },
    )
    assert second.status_code == 200
    assert second.json()["records"][0]["record_id"] != first.json()["records"][0]["record_id"]
    assert second.json()["has_more"] is True
