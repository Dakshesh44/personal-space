import json
from datetime import date, timedelta

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import Milestone, RecoveryAction, Roadmap, RoadmapItem


def apply_recovery(db: Session, roadmap: Roadmap, payload) -> dict:
    """Apply one explicit, user-initiated recovery decision transactionally."""
    action = payload.action
    items = list(db.scalars(select(RoadmapItem).join(Milestone).where(Milestone.roadmap_id == roadmap.id).order_by(RoadmapItem.order_index)))
    details: dict = {"action": action}
    if action == "pause":
        roadmap.status = "paused"
    elif action == "resume":
        roadmap.status = "active"
    elif action == "change_deadline":
        if not payload.target_date:
            raise HTTPException(422, "A target date is required")
        roadmap.target_date = payload.target_date
        details["target_date"] = payload.target_date
    elif action == "move_unfinished":
        if not payload.target_date:
            raise HTTPException(422, "A target date is required")
        cursor = date.fromisoformat(payload.target_date)
        moved = []
        for item in items:
            if item.status in {"pending", "in_progress"}:
                item.planned_date = cursor.isoformat()
                moved.append(item.id)
                cursor += timedelta(days=1)
        details.update(target_date=payload.target_date, moved_item_ids=moved)
    elif action == "split_item":
        item = db.get(RoadmapItem, payload.item_id)
        if not item or item.milestone_id not in {x.milestone_id for x in items}:
            raise HTTPException(404, "Roadmap item not found")
        titles = [title.strip() for title in payload.split_titles if title.strip()]
        if len(titles) < 2:
            raise HTTPException(422, "Provide at least two replacement item titles")
        item.status = "cancelled"
        for offset, title in enumerate(titles):
            db.add(RoadmapItem(milestone_id=item.milestone_id, title=title[:200], order_index=item.order_index + offset, planned_date=item.planned_date))
        details.update(item_id=item.id, split_titles=titles)
    else:
        raise HTTPException(422, "Unsupported recovery action")
    db.add(RecoveryAction(roadmap_id=roadmap.id, action_type=action, details=json.dumps(details)))
    db.commit()
    return details
