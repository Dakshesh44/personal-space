import hmac
import hashlib

from fastapi import Depends, Header, HTTPException
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import settings
from app.db.base import get_db
from app.models import BrowserProfile


def require_local_api_key(x_api_key: str | None = Header(default=None)):
    if (
        not settings.local_api_key
        or not x_api_key
        or not hmac.compare_digest(
            x_api_key.encode("utf-8"), settings.local_api_key.encode("utf-8")
        )
    ):
        raise HTTPException(status_code=401, detail="Invalid local API key")


def require_browser_token(
    x_browser_token: str | None = Header(default=None),
    db: Session = Depends(get_db),
) -> BrowserProfile:
    if not x_browser_token:
        raise HTTPException(status_code=401, detail="Browser profile token required")
    token_hash = hashlib.sha256(x_browser_token.encode("utf-8")).hexdigest()
    profile = db.scalar(select(BrowserProfile).where(
        BrowserProfile.access_token_hash == token_hash,
        BrowserProfile.active.is_(True),
    ))
    if not profile:
        raise HTTPException(status_code=401, detail="Browser profile token is invalid")
    return profile
