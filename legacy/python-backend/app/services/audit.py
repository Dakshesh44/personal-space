from datetime import datetime, timezone
from app.models import AuditLog

def record(db, action: str, entity_type: str, entity_id: str | None = None, device_id: str | None = None):
    db.add(AuditLog(action=action, entity_type=entity_type, entity_id=entity_id, device_id=device_id, created_at=datetime.now(timezone.utc)))
