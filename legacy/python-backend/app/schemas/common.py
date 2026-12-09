from datetime import date, datetime, timezone
from typing import Literal, Optional

from pydantic import BaseModel, ConfigDict, Field, field_serializer, field_validator


class ORMModel(BaseModel):
    model_config = ConfigDict(from_attributes=True)


class EventCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    category: str = "other"
    start_at: datetime
    end_at: Optional[datetime] = None
    recurrence: Literal["none", "weekly"] = "none"
    recurrence_end: Optional[datetime] = None
    duration_minutes: Optional[int] = Field(default=None, ge=0)
    status: str = "logged"
    source_device_id: str = "laptop"
    privacy_class: str = "private"
    notes: Optional[str] = None


class EventRead(EventCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime


class ReminderCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    remind_at: datetime
    category: str = Field(default="study", max_length=50)
    recurrence: Literal["none", "daily", "weekly"] = "none"
    enabled: bool = True
    notes: Optional[str] = Field(default=None, max_length=2000)


class ReminderUpdate(BaseModel):
    title: Optional[str] = Field(default=None, min_length=1, max_length=200)
    remind_at: Optional[datetime] = None
    category: Optional[str] = Field(default=None, max_length=50)
    recurrence: Optional[Literal["none", "daily", "weekly"]] = None
    enabled: Optional[bool] = None
    notes: Optional[str] = Field(default=None, max_length=2000)


class ReminderRead(ReminderCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime

    @field_serializer("remind_at")
    def serialize_remind_at(self, value: datetime) -> datetime:
        return value.replace(tzinfo=timezone.utc) if value.tzinfo is None else value.astimezone(timezone.utc)


class TaskCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    description: Optional[str] = None
    due_at: Optional[datetime] = None
    status: Literal["pending", "in_progress", "completed", "cancelled"] = "pending"
    priority: str = "normal"
    planned_minutes: Optional[int] = Field(default=None, ge=0)
    actual_minutes: int = Field(default=0, ge=0)
    project_id: Optional[str] = None


class TaskRead(TaskCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime


class TaskUpdate(BaseModel):
    title: Optional[str] = Field(default=None, min_length=1, max_length=200)
    description: Optional[str] = None
    due_at: Optional[datetime] = None
    status: Optional[Literal["pending", "in_progress", "completed", "cancelled"]] = None
    priority: Optional[str] = None
    planned_minutes: Optional[int] = Field(default=None, ge=0)
    actual_minutes: Optional[int] = Field(default=None, ge=0)
    project_id: Optional[str] = None


class TaskSubtaskCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)


class TaskSubtaskUpdate(BaseModel):
    title: Optional[str] = Field(default=None, min_length=1, max_length=200)
    status: Optional[Literal["pending", "completed"]] = None


class TaskSubtaskRead(TaskSubtaskCreate, ORMModel):
    id: str
    task_id: str
    status: str
    completed_at: Optional[datetime] = None
    created_at: datetime
    updated_at: datetime


class GoalCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    period: Literal["yearly", "quarterly", "monthly", "weekly", "daily"]
    target_date: Optional[str] = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")
    parent_goal_id: Optional[str] = None
    description: Optional[str] = Field(default=None, max_length=2000)


class GoalUpdate(BaseModel):
    title: Optional[str] = Field(default=None, min_length=1, max_length=200)
    period: Optional[Literal["yearly", "quarterly", "monthly", "weekly", "daily"]] = None
    target_date: Optional[str] = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")
    parent_goal_id: Optional[str] = None
    description: Optional[str] = Field(default=None, max_length=2000)
    status: Optional[Literal["active", "completed", "paused"]] = None


class GoalRead(GoalCreate, ORMModel):
    id: str
    status: str
    created_at: datetime
    updated_at: datetime


class GoalActivityCreate(BaseModel):
    activity: str = Field(min_length=1, max_length=2000)
    activity_date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    occurred_at: datetime
    duration_minutes: int = Field(default=0, ge=0, le=1440)
    category: str = Field(default="goal", max_length=50)

    @field_validator("activity_date")
    @classmethod
    def validate_activity_date(cls, value: str) -> str:
        date.fromisoformat(value)
        return value


class GoalActivityRead(GoalActivityCreate, ORMModel):
    id: str
    goal_id: str


class DistractionLogCreate(BaseModel):
    app_name: str = Field(min_length=1, max_length=100)
    category: str = Field(default="browsing", max_length=50)
    started_at: datetime
    duration_minutes: int = Field(ge=0, le=1440)
    duration_seconds: Optional[int] = Field(default=None, ge=0, le=86400)
    notes: Optional[str] = Field(default=None, max_length=1000)


class DistractionLogRead(DistractionLogCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime


class EventUpdate(BaseModel):
    title: Optional[str] = Field(default=None, min_length=1, max_length=200)
    category: Optional[str] = None
    start_at: Optional[datetime] = None
    end_at: Optional[datetime] = None
    recurrence: Optional[Literal["none", "weekly"]] = None
    recurrence_end: Optional[datetime] = None
    duration_minutes: Optional[int] = Field(default=None, ge=0)
    status: Optional[str] = None
    notes: Optional[str] = None


class PlanCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    planned_start: datetime
    planned_end: Optional[datetime] = None
    planned_minutes: Optional[int] = Field(default=None, ge=0)
    linked_task_id: Optional[str] = None
    category: str = "other"
    status: str = "planned"


class PlanRead(PlanCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime


class PlanUpdate(BaseModel):
    title: Optional[str] = Field(default=None, min_length=1, max_length=200)
    planned_start: Optional[datetime] = None
    planned_end: Optional[datetime] = None
    planned_minutes: Optional[int] = Field(default=None, ge=0)
    linked_task_id: Optional[str] = None
    category: Optional[str] = None
    status: Optional[str] = None


class NoteCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    body: str
    privacy_class: str = "private"


class NoteRead(NoteCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime


class MedicineCreate(BaseModel):
    medicine_name: str = Field(min_length=1, max_length=150)
    scheduled_at: Optional[datetime] = None
    taken_at: Optional[datetime] = None
    status: str = "taken"
    dose: Optional[str] = None
    notes: Optional[str] = None
    privacy_class: str = "sensitive"


class MedicineUpdate(BaseModel):
    scheduled_at: Optional[datetime] = None
    taken_at: Optional[datetime] = None
    status: Optional[str] = None
    dose: Optional[str] = None
    notes: Optional[str] = None


class MedicineRead(MedicineCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime


class DeviceCreate(BaseModel):
    id: str = Field(min_length=1, max_length=100)
    name: str = Field(min_length=1, max_length=150)
    platform: str = Field(min_length=1, max_length=50)
    public_key: Optional[str] = None


class DeviceRead(DeviceCreate, ORMModel):
    active: bool
    last_seen_at: Optional[datetime] = None
    created_at: datetime
    updated_at: datetime


class SyncEnvelope(BaseModel):
    record_id: str
    operation: str = Field(pattern="^(upsert|delete)$")
    version: int = Field(ge=1)
    encrypted_payload: str = Field(min_length=1)


class SyncBatch(BaseModel):
    device_id: str = Field(min_length=1, max_length=100)
    records: list[SyncEnvelope]


class BrowserProfileUpsert(BaseModel):
    id: str = Field(min_length=1, max_length=36)
    browser: Literal["chrome", "edge", "brave"]
    label: str = Field(min_length=1, max_length=80)


class BrowserActivitySegment(BaseModel):
    id: str = Field(min_length=1, max_length=36)
    profile_id: str = Field(min_length=1, max_length=36)
    domain: str = Field(min_length=1, max_length=253)
    started_at: datetime
    duration_seconds: int = Field(ge=1, le=3600)


class BrowserActivityBatch(BaseModel):
    segments: list[BrowserActivitySegment] = Field(max_length=100)


class BrowserTrackingControlUpdate(BaseModel):
    enabled: bool


class AIQuery(BaseModel):
    question: str = Field(min_length=1, max_length=2000)
    max_records: int = Field(default=50, ge=1, le=200)


class AIResponse(BaseModel):
    answer: str
    model: str
    context_records: int


class AIActionQuery(BaseModel):
    question: str = Field(min_length=1, max_length=2000)
    local_date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    local_time: str = Field(pattern=r"^([01]\d|2[0-3]):[0-5]\d$")
    max_records: int = Field(default=50, ge=1, le=200)


class AIActionIntent(BaseModel):
    model_config = ConfigDict(extra="forbid")

    intent: Literal["question", "task", "task_subtask", "plan", "event", "note", "goal", "goal_activity", "roadmap_item", "study_session", "habit_create", "medicine_taken", "habit_checkin", "health", "expense", "distraction", "reflection", "none"]
    operation: Literal["create", "update", "delete"] = "create"
    target_title: Optional[str] = Field(default=None, max_length=200)
    changes: dict[str, object] = Field(default_factory=dict)
    goal_title: Optional[str] = Field(default=None, max_length=200)
    activity: Optional[str] = Field(default=None, max_length=2000)
    occurred_at: Optional[str] = None
    title: Optional[str] = Field(default=None, max_length=200)
    date: Optional[str] = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")
    time: Optional[str] = Field(default=None, pattern=r"^([01]\d|2[0-3]):[0-5]\d$")
    duration_minutes: Optional[int] = Field(default=None, ge=0, le=1440)
    priority: Literal["low", "normal", "high"] = "normal"
    category: str = Field(default="personal", max_length=50)
    medicine_name: Optional[str] = Field(default=None, max_length=150)
    habit_name: Optional[str] = Field(default=None, max_length=150)
    summary: Optional[str] = Field(default=None, max_length=2000)
    wins: Optional[str] = Field(default=None, max_length=2000)
    blockers: Optional[str] = Field(default=None, max_length=2000)
    adjustments: Optional[str] = Field(default=None, max_length=2000)
    answer: Optional[str] = Field(default=None, max_length=4000)
    amount: Optional[float] = Field(default=None, gt=0)
    currency: Optional[str] = Field(default=None, min_length=3, max_length=3)
    metric: Optional[str] = Field(default=None, max_length=100)
    value: Optional[float] = None
    unit: Optional[str] = Field(default=None, max_length=30)
    notes: Optional[str] = Field(default=None, max_length=2000)
    cadence: Optional[str] = Field(default=None, max_length=50)
    period: Optional[Literal["yearly", "quarterly", "monthly", "weekly", "daily"]] = None
    app_name: Optional[str] = Field(default=None, max_length=100)
    parent_task_title: Optional[str] = Field(default=None, max_length=200)
    parent_goal_title: Optional[str] = Field(default=None, max_length=200)


class AIActionBatch(BaseModel):
    model_config = ConfigDict(extra="forbid")

    items: list[AIActionIntent] = Field(default_factory=list, max_length=12)
    answer: Optional[str] = Field(default=None, max_length=4000)


class AIActionApply(BaseModel):
    local_date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    local_time: str = Field(pattern=r"^([01]\d|2[0-3]):[0-5]\d$")
    items: list[AIActionIntent] = Field(min_length=1, max_length=12)
    confirmed: bool = False


class AIActionResponse(AIActionIntent):
    title: Optional[str] = Field(default=None, max_length=200)
    date: Optional[str] = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")
    time: Optional[str] = Field(default=None, pattern=r"^([01]\d|2[0-3]):[0-5]\d$")
    duration_minutes: Optional[int] = Field(default=None, ge=0, le=1440)
    category: str = Field(default="personal", max_length=50)
    medicine_name: Optional[str] = Field(default=None, max_length=150)
    habit_name: Optional[str] = Field(default=None, max_length=150)
    summary: Optional[str] = Field(default=None, max_length=2000)
    wins: Optional[str] = Field(default=None, max_length=2000)
    blockers: Optional[str] = Field(default=None, max_length=2000)
    adjustments: Optional[str] = Field(default=None, max_length=2000)
    answer: Optional[str] = Field(default=None, max_length=4000)
    amount: Optional[float] = Field(default=None, gt=0)
    currency: Optional[str] = Field(default=None, min_length=3, max_length=3)
    metric: Optional[str] = Field(default=None, max_length=100)
    value: Optional[float] = None
    unit: Optional[str] = Field(default=None, max_length=30)
    notes: Optional[str] = Field(default=None, max_length=2000)
    cadence: Optional[str] = Field(default=None, max_length=50)
    items: list[AIActionIntent] = Field(default_factory=list, max_length=12)
    model: str = ""
    context_records: int = 0


class ExpenseCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    amount: float = Field(gt=0)
    currency: str = Field(default="INR", min_length=3, max_length=3)
    category: str = Field(default="other", max_length=50)
    spent_at: datetime
    notes: Optional[str] = Field(default=None, max_length=2000)


class ExpenseRead(ExpenseCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime

class HabitCreate(BaseModel):
    name: str = Field(min_length=1, max_length=150)
    cadence: str = "daily"
    active: bool = True


class HabitUpdate(BaseModel):
    name: Optional[str] = Field(default=None, min_length=1, max_length=150)
    cadence: Optional[str] = None
    active: Optional[bool] = None


class HabitRead(HabitCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime


class HealthLogCreate(BaseModel):
    logged_at: datetime
    metric: str = Field(min_length=1, max_length=100)
    value: Optional[float] = None
    unit: Optional[str] = None
    notes: Optional[str] = None
    privacy_class: str = "sensitive"


class HealthLogRead(HealthLogCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime


class StudySessionCreate(BaseModel):
    subject: str = Field(min_length=1, max_length=150)
    started_at: datetime
    ended_at: Optional[datetime] = None
    duration_minutes: int = Field(default=0, ge=0)
    notes: Optional[str] = None
    task_id: Optional[str] = None
    goal_id: Optional[str] = None
    roadmap_item_id: Optional[str] = None


class StudySessionRead(StudySessionCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime


class ExamCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    subject: Optional[str] = None
    date: Optional[datetime] = None
    target_score: Optional[str] = None
    status: str = "upcoming"
    notes: Optional[str] = None
    unit_count: int = Field(default=0, ge=0, le=100)

class ExamRead(ExamCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime

class ExamUpdate(BaseModel):
    title: Optional[str] = Field(default=None, min_length=1, max_length=200)
    subject: Optional[str] = None
    date: Optional[datetime] = None
    target_score: Optional[str] = None
    status: Optional[str] = None
    notes: Optional[str] = None
    unit_count: Optional[int] = Field(default=None, ge=0, le=100)

class ExamTopicCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    confidence_level: int = Field(default=0, ge=0, le=100)
    status: str = "not_started"
    unit_index: int = Field(default=1, ge=1, le=100)
    position: int = Field(default=0, ge=0)
    importance: str = "normal"
    difficult: bool = False
    revision_needed: bool = False
    personal_notes: Optional[str] = None

class ExamTopicRead(ExamTopicCreate, ORMModel):
    id: str
    exam_id: str
    created_at: datetime
    updated_at: datetime

class ExamTopicUpdate(BaseModel):
    title: Optional[str] = Field(default=None, min_length=1, max_length=200)
    confidence_level: Optional[int] = Field(default=None, ge=0, le=100)
    status: Optional[str] = None
    unit_index: Optional[int] = Field(default=None, ge=1, le=100)
    position: Optional[int] = Field(default=None, ge=0)
    importance: Optional[str] = None
    difficult: Optional[bool] = None
    revision_needed: Optional[bool] = None
    personal_notes: Optional[str] = None


class ReadingSessionCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    started_at: datetime
    ended_at: Optional[datetime] = None
    duration_minutes: int = Field(default=0, ge=0)
    pages: Optional[int] = Field(default=None, ge=0)


class ReadingSessionRead(ReadingSessionCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime


class ProjectCreate(BaseModel):
    name: str = Field(min_length=1, max_length=200)
    description: Optional[str] = None
    status: str = "active"


class ProjectRead(ProjectCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime


class ReflectionCreate(BaseModel):
    date_key: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    summary: Optional[str] = None
    wins: Optional[str] = None
    blockers: Optional[str] = None
    adjustments: Optional[str] = None


class ReflectionRead(ReflectionCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime

class RoutineCreate(BaseModel):
    name: str = Field(min_length=1, max_length=150)
    cadence: str = "daily"
    start_time: Optional[str] = Field(default=None, pattern=r"^([01]\d|2[0-3]):[0-5]\d$")
    duration_minutes: int = Field(default=0, ge=0)
    category: str = "routine"
    active: bool = True

class RoutineRead(RoutineCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime

class HabitLogCreate(BaseModel):
    habit_id: str
    completed_at: datetime
    note: Optional[str] = None

class HabitLogRead(HabitLogCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime

class SearchResult(BaseModel):
    type: str
    id: str
    title: str
    snippet: Optional[str] = None
    updated_at: Optional[datetime] = None

class ExportOptions(BaseModel):
    include_sensitive: bool = False
    include_sync_metadata: bool = False

class ImportPayload(BaseModel):
    version: int = 1
    exported_at: datetime
    data: dict


class RoadmapCreate(BaseModel):
    goal_id: str
    title: str = Field(min_length=1, max_length=200)
    start_date: Optional[str] = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")
    target_date: Optional[str] = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")
    pace_type: Literal["manual", "daily", "fixed_target"] = "manual"
    status: Literal["active", "paused", "completed"] = "active"


class RoadmapGenerateRequest(BaseModel):
    """Natural-language syllabus used to create a dated, editable roadmap."""
    goal_id: str
    title: str = Field(min_length=1, max_length=200)
    topics: str = Field(min_length=3, max_length=20000)
    start_date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    target_date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    study_days_per_week: int = Field(default=7, ge=1, le=7)


class RoadmapUpdate(BaseModel):
    title: Optional[str] = Field(default=None, min_length=1, max_length=200)
    start_date: Optional[str] = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")
    target_date: Optional[str] = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")
    pace_type: Optional[Literal["manual", "daily", "fixed_target"]] = None
    status: Optional[Literal["active", "paused", "completed"]] = None


class RoadmapRead(RoadmapCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime


class MilestoneCreate(BaseModel):
    title: str = Field(min_length=1, max_length=200)
    order_index: Optional[int] = Field(default=None, ge=0)
    planned_start: Optional[str] = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")
    planned_end: Optional[str] = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")


class MilestoneRead(MilestoneCreate, ORMModel):
    id: str
    roadmap_id: str
    status: str
    created_at: datetime
    updated_at: datetime


class RoadmapItemCreate(BaseModel):
    milestone_id: Optional[str] = None
    title: str = Field(min_length=1, max_length=200)
    order_index: Optional[int] = Field(default=None, ge=0)
    planned_date: Optional[str] = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")


class RoadmapItemUpdate(BaseModel):
    title: Optional[str] = Field(default=None, min_length=1, max_length=200)
    milestone_id: Optional[str] = None
    order_index: Optional[int] = Field(default=None, ge=0)
    planned_date: Optional[str] = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")
    status: Optional[Literal["pending", "in_progress", "completed", "cancelled"]] = None
    progress: Optional[int] = Field(default=None, ge=0, le=100)


class RoadmapItemRead(RoadmapItemCreate, ORMModel):
    id: str
    milestone_id: str
    completion_date: Optional[str] = None
    status: str
    progress: int
    created_at: datetime
    updated_at: datetime


class CheckInCreate(BaseModel):
    goal_id: Optional[str] = None
    roadmap_item_id: Optional[str] = None
    date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    result: Literal["complete", "partial", "not_done"]
    progress_percent: int = Field(default=0, ge=0, le=100)
    reason: Optional[str] = Field(default=None, max_length=2000)
    note: Optional[str] = Field(default=None, max_length=2000)


class CheckInRead(CheckInCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime


class FocusSessionCreate(BaseModel):
    subject: str = Field(min_length=1, max_length=150)
    started_at: datetime
    ended_at: Optional[datetime] = None
    duration_minutes: int = Field(default=0, ge=0)
    notes: Optional[str] = None
    goal_id: Optional[str] = None
    roadmap_item_id: Optional[str] = None
    task_id: Optional[str] = None


class FocusSessionRead(FocusSessionCreate, ORMModel):
    id: str
    created_at: datetime
    updated_at: datetime


class RecoveryRequest(BaseModel):
    action: Literal["move_unfinished", "change_deadline", "split_item", "pause", "resume"]
    target_date: Optional[str] = Field(default=None, pattern=r"^\d{4}-\d{2}-\d{2}$")
    item_id: Optional[str] = None
    split_titles: list[str] = Field(default_factory=list, max_length=10)


class AIChatRequest(BaseModel):
    message: str = Field(min_length=1, max_length=2000)
    context_type: Literal["chat", "check_in", "weekly_review"] = "chat"


class AIChatResponse(BaseModel):
    message: str
    observation: dict = Field(default_factory=lambda: {"type": "NONE"})
    suggested_actions: list[dict] = Field(default_factory=list)
    requires_confirmation: bool = True


class AIOrchestrateRequest(BaseModel):
    message: str = Field(min_length=1, max_length=4000)
    session_id: str = Field(default="default", min_length=1, max_length=100)
    page_context: Optional[str] = Field(default=None, max_length=80)
    local_date: str = Field(pattern=r"^\d{4}-\d{2}-\d{2}$")
    local_time: str = Field(pattern=r"^([01]\d|2[0-3]):[0-5]\d$")


class AIOrchestrateResponse(BaseModel):
    message: str
    suggested_actions: list[AIActionIntent] = Field(default_factory=list)
    insights: list[dict] = Field(default_factory=list)
    tools_used: list[str] = Field(default_factory=list)
    model: str
    requires_confirmation: bool = True
    timings_ms: dict[str, int] = Field(default_factory=dict)

class GenericStatusUpdate(BaseModel):
    status: Optional[str] = None

class NoteUpdate(BaseModel):
    title: Optional[str] = Field(default=None, min_length=1, max_length=200)
    body: Optional[str] = None
    privacy_class: Optional[str] = None

class ProjectUpdate(BaseModel):
    name: Optional[str] = Field(default=None, min_length=1, max_length=200)
    description: Optional[str] = None
    status: Optional[str] = None
