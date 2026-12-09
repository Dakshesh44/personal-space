from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import inspect, text

from app.api.routes import browser_router, router
from app.db.base import Base, engine
from app import models  # noqa: F401 - registers models


@asynccontextmanager
async def lifespan(app: FastAPI):
    Base.metadata.create_all(bind=engine)
    # `create_all` intentionally does not modify existing SQLite tables.  The
    # app has no external migration dependency, so keep additive compatibility
    # migrations here for installations created by earlier desktop releases.
    additions = {
        "events": {"recurrence": "VARCHAR(20) DEFAULT 'none'", "recurrence_end": "DATETIME"},
        "tasks": {"goal_id": "VARCHAR(36)", "roadmap_item_id": "VARCHAR(36)"},
        "study_sessions": {"goal_id": "VARCHAR(36)", "roadmap_item_id": "VARCHAR(36)", "task_id": "VARCHAR(36)"},
        "notes": {"goal_id": "VARCHAR(36)", "roadmap_item_id": "VARCHAR(36)", "task_id": "VARCHAR(36)"},
        "browser_profiles": {"access_token_hash": "VARCHAR(64)", "last_seen_at": "DATETIME"},
        "distraction_logs": {"duration_seconds": "INTEGER"},
        "exams": {"unit_count": "INTEGER DEFAULT 0"},
        "exam_topics": {"unit_index": "INTEGER DEFAULT 1", "position": "INTEGER DEFAULT 0", "importance": "VARCHAR(20) DEFAULT 'normal'", "difficult": "BOOLEAN DEFAULT 0", "revision_needed": "BOOLEAN DEFAULT 0", "personal_notes": "TEXT"},
    }
    with engine.begin() as connection:
        inspector = inspect(connection)
        for table, columns in additions.items():
            existing = {column["name"] for column in inspector.get_columns(table)}
            for name, definition in columns.items():
                if name not in existing:
                    connection.execute(text(f"ALTER TABLE {table} ADD COLUMN {name} {definition}"))
    yield


app = FastAPI(
    title="Personal Space Local Service",
    version="0.1.0",
    description="Local-first personal life OS service. Sensitive data stays local; sync payloads are opaque encrypted envelopes.",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:3000", "http://127.0.0.1:3000"],
    allow_origin_regex=r"^chrome-extension://[a-p]{32}$",
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(router, prefix="/api/v1")
app.include_router(browser_router, prefix="/api/v1")
