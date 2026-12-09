from __future__ import annotations

from datetime import datetime, timezone
from typing import Optional
from uuid import uuid4

from sqlalchemy import Boolean, DateTime, Float, ForeignKey, Integer, String, Text, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


def uid() -> str:
    return str(uuid4())


class TimestampMixin:
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)


class Event(TimestampMixin, Base):
    __tablename__ = "events"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    title: Mapped[str] = mapped_column(String(200))
    category: Mapped[str] = mapped_column(String(50), default="other", index=True)
    start_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    end_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    recurrence: Mapped[str] = mapped_column(String(20), default="none", index=True)
    recurrence_end: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    duration_minutes: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    status: Mapped[str] = mapped_column(String(30), default="logged")
    source_device_id: Mapped[str] = mapped_column(String(100), default="laptop")
    privacy_class: Mapped[str] = mapped_column(String(30), default="private")
    notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    deleted: Mapped[bool] = mapped_column(Boolean, default=False, index=True)


class Reminder(TimestampMixin, Base):
    __tablename__ = "reminders"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    title: Mapped[str] = mapped_column(String(200))
    remind_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    category: Mapped[str] = mapped_column(String(50), default="study")
    recurrence: Mapped[str] = mapped_column(String(20), default="none")
    enabled: Mapped[bool] = mapped_column(Boolean, default=True, index=True)
    notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)


class Task(TimestampMixin, Base):
    __tablename__ = "tasks"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    title: Mapped[str] = mapped_column(String(200))
    description: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    due_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    status: Mapped[str] = mapped_column(String(30), default="pending", index=True)
    priority: Mapped[str] = mapped_column(String(20), default="normal")
    planned_minutes: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    actual_minutes: Mapped[int] = mapped_column(Integer, default=0)
    project_id: Mapped[Optional[str]] = mapped_column(String(36), ForeignKey("projects.id"), nullable=True)
    goal_id: Mapped[Optional[str]] = mapped_column(String(36), ForeignKey("goals.id"), nullable=True, index=True)
    roadmap_item_id: Mapped[Optional[str]] = mapped_column(String(36), ForeignKey("roadmap_items.id"), nullable=True, index=True)


class TaskSubtask(TimestampMixin, Base):
    __tablename__ = "task_subtasks"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    task_id: Mapped[str] = mapped_column(String(36), ForeignKey("tasks.id"), index=True)
    title: Mapped[str] = mapped_column(String(200))
    status: Mapped[str] = mapped_column(String(30), default="pending")
    completed_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)


class Goal(TimestampMixin, Base):
    __tablename__ = "goals"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    title: Mapped[str] = mapped_column(String(200))
    period: Mapped[str] = mapped_column(String(20), index=True)
    target_date: Mapped[Optional[str]] = mapped_column(String(10), nullable=True)
    parent_goal_id: Mapped[Optional[str]] = mapped_column(String(36), ForeignKey("goals.id"), nullable=True, index=True)
    description: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    status: Mapped[str] = mapped_column(String(20), default="active", index=True)


class GoalActivity(Base):
    __tablename__ = "goal_activities"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    goal_id: Mapped[str] = mapped_column(String(36), ForeignKey("goals.id"), index=True)
    activity: Mapped[str] = mapped_column(Text)
    activity_date: Mapped[str] = mapped_column(String(10), index=True)
    occurred_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    duration_minutes: Mapped[int] = mapped_column(Integer, default=0)
    category: Mapped[str] = mapped_column(String(50), default="goal")


class Plan(TimestampMixin, Base):
    __tablename__ = "plans"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    title: Mapped[str] = mapped_column(String(200))
    planned_start: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    planned_end: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    planned_minutes: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    linked_task_id: Mapped[Optional[str]] = mapped_column(String(36), ForeignKey("tasks.id"), nullable=True)
    category: Mapped[str] = mapped_column(String(50), default="other")
    status: Mapped[str] = mapped_column(String(30), default="planned")


class Habit(TimestampMixin, Base):
    __tablename__ = "habits"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    name: Mapped[str] = mapped_column(String(150))
    cadence: Mapped[str] = mapped_column(String(50), default="daily")
    active: Mapped[bool] = mapped_column(Boolean, default=True)


class MedicineRecord(TimestampMixin, Base):
    __tablename__ = "medicine_records"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    medicine_name: Mapped[str] = mapped_column(String(150))
    scheduled_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    taken_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    status: Mapped[str] = mapped_column(String(30), default="taken")
    dose: Mapped[Optional[str]] = mapped_column(String(100), nullable=True)
    notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    privacy_class: Mapped[str] = mapped_column(String(30), default="sensitive")


class HealthLog(TimestampMixin, Base):
    __tablename__ = "health_logs"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    logged_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    metric: Mapped[str] = mapped_column(String(100))
    value: Mapped[Optional[float]] = mapped_column(Float, nullable=True)
    unit: Mapped[Optional[str]] = mapped_column(String(30), nullable=True)
    notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    privacy_class: Mapped[str] = mapped_column(String(30), default="sensitive")


class Expense(TimestampMixin, Base):
    __tablename__ = "expenses"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    title: Mapped[str] = mapped_column(String(200))
    amount: Mapped[float] = mapped_column(Float)
    currency: Mapped[str] = mapped_column(String(3), default="INR")
    category: Mapped[str] = mapped_column(String(50), default="other", index=True)
    spent_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, index=True)
    notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)


class StudySession(TimestampMixin, Base):
    __tablename__ = "study_sessions"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    subject: Mapped[str] = mapped_column(String(150))
    started_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    ended_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    duration_minutes: Mapped[int] = mapped_column(Integer, default=0)
    notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    goal_id: Mapped[Optional[str]] = mapped_column(String(36), ForeignKey("goals.id"), nullable=True, index=True)
    roadmap_item_id: Mapped[Optional[str]] = mapped_column(String(36), ForeignKey("roadmap_items.id"), nullable=True, index=True)
    task_id: Mapped[Optional[str]] = mapped_column(String(36), ForeignKey("tasks.id"), nullable=True, index=True)


class DistractionLog(TimestampMixin, Base):
    __tablename__ = "distraction_logs"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    app_name: Mapped[str] = mapped_column(String(100), index=True)
    category: Mapped[str] = mapped_column(String(50), default="browsing", index=True)
    started_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    duration_minutes: Mapped[int] = mapped_column(Integer, default=0)
    duration_seconds: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)
    notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)


class BrowserProfile(TimestampMixin, Base):
    __tablename__ = "browser_profiles"
    id: Mapped[str] = mapped_column(String(36), primary_key=True)
    browser: Mapped[str] = mapped_column(String(20), index=True)
    label: Mapped[str] = mapped_column(String(80))
    active: Mapped[bool] = mapped_column(Boolean, default=True, index=True)
    clear_before: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    access_token_hash: Mapped[Optional[str]] = mapped_column(String(64), nullable=True, unique=True)
    last_seen_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)


class BrowserActivity(Base):
    __tablename__ = "browser_activity"
    id: Mapped[str] = mapped_column(String(36), primary_key=True)
    profile_id: Mapped[str] = mapped_column(String(36), ForeignKey("browser_profiles.id"), index=True)
    domain: Mapped[str] = mapped_column(String(253), index=True)
    started_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    duration_seconds: Mapped[int] = mapped_column(Integer, default=0)


class BrowserTrackingControl(Base):
    __tablename__ = "browser_tracking_control"
    id: Mapped[str] = mapped_column(String(20), primary_key=True, default="global")
    enabled: Mapped[bool] = mapped_column(Boolean, default=True)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)


class ActivityCategoryOverride(TimestampMixin, Base):
    __tablename__ = "activity_category_overrides"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    kind: Mapped[str] = mapped_column(String(20), index=True)
    value: Mapped[str] = mapped_column(String(253), index=True)
    category: Mapped[str] = mapped_column(String(40))
    __table_args__ = (UniqueConstraint("kind", "value", name="uq_activity_category_kind_value"),)


class Exam(TimestampMixin, Base):
    __tablename__ = "exams"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    title: Mapped[str] = mapped_column(String(200))
    subject: Mapped[Optional[str]] = mapped_column(String(150), nullable=True)
    date: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    target_score: Mapped[Optional[str]] = mapped_column(String(100), nullable=True)
    status: Mapped[str] = mapped_column(String(30), default="upcoming")
    notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    unit_count: Mapped[int] = mapped_column(Integer, default=0)


class ExamTopic(TimestampMixin, Base):
    __tablename__ = "exam_topics"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    exam_id: Mapped[str] = mapped_column(String(36), ForeignKey("exams.id"), index=True)
    title: Mapped[str] = mapped_column(String(200))
    confidence_level: Mapped[int] = mapped_column(Integer, default=0)
    status: Mapped[str] = mapped_column(String(30), default="not_started")
    unit_index: Mapped[int] = mapped_column(Integer, default=1)
    position: Mapped[int] = mapped_column(Integer, default=0)
    importance: Mapped[str] = mapped_column(String(20), default="normal")
    difficult: Mapped[bool] = mapped_column(Boolean, default=False)
    revision_needed: Mapped[bool] = mapped_column(Boolean, default=False)
    personal_notes: Mapped[Optional[str]] = mapped_column(Text, nullable=True)


class ReadingSession(TimestampMixin, Base):
    __tablename__ = "reading_sessions"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    title: Mapped[str] = mapped_column(String(200))
    started_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    ended_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    duration_minutes: Mapped[int] = mapped_column(Integer, default=0)
    pages: Mapped[Optional[int]] = mapped_column(Integer, nullable=True)


class Project(TimestampMixin, Base):
    __tablename__ = "projects"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    name: Mapped[str] = mapped_column(String(200), unique=True)
    description: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    status: Mapped[str] = mapped_column(String(30), default="active")


class Note(TimestampMixin, Base):
    __tablename__ = "notes"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    title: Mapped[str] = mapped_column(String(200))
    body: Mapped[str] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    updated_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, onupdate=utcnow)
    privacy_class: Mapped[str] = mapped_column(String(30), default="private")
    goal_id: Mapped[Optional[str]] = mapped_column(String(36), ForeignKey("goals.id"), nullable=True, index=True)
    roadmap_item_id: Mapped[Optional[str]] = mapped_column(String(36), ForeignKey("roadmap_items.id"), nullable=True, index=True)
    task_id: Mapped[Optional[str]] = mapped_column(String(36), ForeignKey("tasks.id"), nullable=True, index=True)


class Roadmap(TimestampMixin, Base):
    __tablename__ = "roadmaps"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    goal_id: Mapped[str] = mapped_column(String(36), ForeignKey("goals.id"), index=True)
    title: Mapped[str] = mapped_column(String(200))
    start_date: Mapped[Optional[str]] = mapped_column(String(10), nullable=True)
    target_date: Mapped[Optional[str]] = mapped_column(String(10), nullable=True)
    pace_type: Mapped[str] = mapped_column(String(30), default="manual")
    status: Mapped[str] = mapped_column(String(20), default="active", index=True)


class Milestone(TimestampMixin, Base):
    __tablename__ = "milestones"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    roadmap_id: Mapped[str] = mapped_column(String(36), ForeignKey("roadmaps.id"), index=True)
    title: Mapped[str] = mapped_column(String(200))
    order_index: Mapped[int] = mapped_column(Integer, default=0)
    planned_start: Mapped[Optional[str]] = mapped_column(String(10), nullable=True)
    planned_end: Mapped[Optional[str]] = mapped_column(String(10), nullable=True)
    status: Mapped[str] = mapped_column(String(20), default="active")


class RoadmapItem(TimestampMixin, Base):
    __tablename__ = "roadmap_items"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    milestone_id: Mapped[str] = mapped_column(String(36), ForeignKey("milestones.id"), index=True)
    title: Mapped[str] = mapped_column(String(200))
    order_index: Mapped[int] = mapped_column(Integer, default=0)
    planned_date: Mapped[Optional[str]] = mapped_column(String(10), nullable=True, index=True)
    completion_date: Mapped[Optional[str]] = mapped_column(String(10), nullable=True, index=True)
    status: Mapped[str] = mapped_column(String(20), default="pending", index=True)
    progress: Mapped[int] = mapped_column(Integer, default=0)


class CheckIn(TimestampMixin, Base):
    __tablename__ = "check_ins"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    goal_id: Mapped[Optional[str]] = mapped_column(String(36), ForeignKey("goals.id"), nullable=True, index=True)
    roadmap_item_id: Mapped[Optional[str]] = mapped_column(String(36), ForeignKey("roadmap_items.id"), nullable=True, index=True)
    date: Mapped[str] = mapped_column(String(10), index=True)
    result: Mapped[str] = mapped_column(String(20))
    progress_percent: Mapped[int] = mapped_column(Integer, default=0)
    reason: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    note: Mapped[Optional[str]] = mapped_column(Text, nullable=True)


class AIInteraction(Base):
    __tablename__ = "ai_interactions"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    timestamp: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, index=True)
    type: Mapped[str] = mapped_column(String(40))
    context_hash: Mapped[Optional[str]] = mapped_column(String(128), nullable=True)
    user_message: Mapped[str] = mapped_column(Text)
    ai_response: Mapped[str] = mapped_column(Text)


class RecoveryAction(TimestampMixin, Base):
    __tablename__ = "recovery_actions"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    roadmap_id: Mapped[str] = mapped_column(String(36), ForeignKey("roadmaps.id"), index=True)
    action_type: Mapped[str] = mapped_column(String(30), index=True)
    details: Mapped[Optional[str]] = mapped_column(Text, nullable=True)


class DailyReflection(TimestampMixin, Base):
    __tablename__ = "daily_reflections"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    date_key: Mapped[str] = mapped_column(String(10), unique=True, index=True)
    summary: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    wins: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    blockers: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    adjustments: Mapped[Optional[str]] = mapped_column(Text, nullable=True)




class Device(TimestampMixin, Base):
    __tablename__ = "devices"
    id: Mapped[str] = mapped_column(String(100), primary_key=True)
    name: Mapped[str] = mapped_column(String(150))
    platform: Mapped[str] = mapped_column(String(50))
    public_key: Mapped[Optional[str]] = mapped_column(Text, nullable=True)
    active: Mapped[bool] = mapped_column(Boolean, default=True)
    last_seen_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)

class SyncRecord(Base):
    __tablename__ = "sync_records"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    device_id: Mapped[str] = mapped_column(String(100), index=True)
    record_id: Mapped[str] = mapped_column(String(100), index=True)
    operation: Mapped[str] = mapped_column(String(20))
    version: Mapped[int] = mapped_column(Integer, default=1)
    encrypted_payload: Mapped[str] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow)
    acked_at: Mapped[Optional[datetime]] = mapped_column(DateTime(timezone=True), nullable=True)
    __table_args__ = (UniqueConstraint("device_id", "record_id", "version", name="uq_sync_record_version"),)

class Routine(TimestampMixin, Base):
    __tablename__ = "routines"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    name: Mapped[str] = mapped_column(String(150))
    cadence: Mapped[str] = mapped_column(String(50), default="daily")
    start_time: Mapped[Optional[str]] = mapped_column(String(5), nullable=True)
    duration_minutes: Mapped[int] = mapped_column(Integer, default=0)
    category: Mapped[str] = mapped_column(String(50), default="routine")
    active: Mapped[bool] = mapped_column(Boolean, default=True)

class HabitLog(TimestampMixin, Base):
    __tablename__ = "habit_logs"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    habit_id: Mapped[str] = mapped_column(String(36), ForeignKey("habits.id"), index=True)
    completed_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), index=True)
    note: Mapped[Optional[str]] = mapped_column(Text, nullable=True)

class AuditLog(Base):
    __tablename__ = "audit_logs"
    id: Mapped[str] = mapped_column(String(36), primary_key=True, default=uid)
    action: Mapped[str] = mapped_column(String(50), index=True)
    entity_type: Mapped[str] = mapped_column(String(50), index=True)
    entity_id: Mapped[Optional[str]] = mapped_column(String(100), nullable=True, index=True)
    device_id: Mapped[Optional[str]] = mapped_column(String(100), nullable=True)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), default=utcnow, index=True)
