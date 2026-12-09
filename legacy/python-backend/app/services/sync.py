from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime, timezone
from typing import Iterable

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import SyncRecord


@dataclass(frozen=True)
class SyncDecision:
    accepted: bool
    reason: str


def choose_version(existing: SyncRecord | None, incoming_version: int) -> SyncDecision:
    """Use monotonic per-record versions as the first conflict boundary.

    A lower version is stale, an equal version is an idempotent replay, and a
    higher version is the newest candidate. Actual field-level merge belongs
    above this layer because different record types have different semantics.
    """
    if existing is None:
        return SyncDecision(True, "new")
    if incoming_version < existing.version:
        return SyncDecision(False, "stale_version")
    if incoming_version == existing.version:
        return SyncDecision(False, "duplicate_version")
    return SyncDecision(True, "newer_version")


def apply_batch(db: Session, device_id: str, records: Iterable[dict]) -> dict:
    accepted: list[str] = []
    accepted_records: list[dict] = []
    rejected: list[dict] = []

    for record in records:
        stmt = select(SyncRecord).where(
            SyncRecord.record_id == record["record_id"],
            SyncRecord.version == record["version"],
        )
        existing_same = db.scalar(stmt)
        if existing_same:
            rejected.append({"record_id": record["record_id"], "reason": "duplicate_version"})
            continue

        latest = db.scalar(
            select(SyncRecord)
            .where(SyncRecord.record_id == record["record_id"])
            .order_by(SyncRecord.version.desc())
            .limit(1)
        )
        decision = choose_version(latest, record["version"])
        if not decision.accepted:
            rejected.append({"record_id": record["record_id"], "reason": decision.reason})
            continue

        db.add(
            SyncRecord(
                device_id=device_id,
                record_id=record["record_id"],
                operation=record["operation"],
                version=record["version"],
                encrypted_payload=record["encrypted_payload"],
                created_at=datetime.now(timezone.utc),
            )
        )
        accepted.append(record["record_id"])
        accepted_records.append({"record_id": record["record_id"], "version": record["version"]})

    db.commit()
    return {"accepted": accepted, "accepted_records": accepted_records, "rejected": rejected}
