# Database schema

## Java service schema

The Java service uses SQLite and runs versioned SQL through Flyway at startup. The initial migration creates these core tables; IDs are UUID strings and timestamps are SQLite UTC timestamps.

| Table | Columns |
|---|---|
| `tasks` | `id` (PK), `title`, `description`, `status`, `priority`, `planned_minutes`, `due_at`, `actual_minutes`, `project_id`, `goal_id`, `roadmap_item_id`, `created_at`, `updated_at` |
| `goals` | `id` (PK), `title`, `description`, `period`, `target_date`, `parent_goal_id`, `status`, `created_at`, `updated_at` |
| `events` | `id` (PK), `title`, `category`, `start_at`, `end_at`, `recurrence`, `recurrence_end`, `duration_minutes`, `status`, `source_device_id`, `privacy_class`, `notes`, `deleted`, `created_at`, `updated_at` |
| `notes` | `id` (PK), `title`, `body`, `privacy_class`, `goal_id`, `roadmap_item_id`, `task_id`, `created_at`, `updated_at` |
| `projects` | `id` (PK), `name` (unique), `description`, `status`, `created_at`, `updated_at` |
| `expenses` | `id` (PK), `title`, `amount`, `currency`, `category`, `spent_at`, `notes`, `created_at`, `updated_at` |
| `shopping_items` | `id` (PK), `title`, `quantity`, `category`, `status`, `notes`, `created_at`, `updated_at` |
| `habits` | `id` (PK), `name`, `cadence`, `active`, `created_at`, `updated_at` |
| `habit_logs` | `id` (PK), `habit_id`, `completed_at`, `note`, `created_at`, `updated_at` |
| `health_logs` | `id` (PK), `logged_at`, `metric`, `value`, `unit`, `notes`, `privacy_class`, `created_at`, `updated_at` |
| `medicine_records` | `id` (PK), `medicine_name`, `scheduled_at`, `taken_at`, `status`, `dose`, `notes`, `privacy_class`, `created_at`, `updated_at` |
| `plans` | `id` (PK), `title`, `planned_start`, `planned_end`, `planned_minutes`, `linked_task_id`, `category`, `status`, `created_at`, `updated_at` |
| `study_sessions` | `id` (PK), `subject`, `started_at`, `ended_at`, `duration_minutes`, `notes`, `goal_id`, `roadmap_item_id`, `task_id`, `created_at`, `updated_at` |
| `distraction_logs` | `id` (PK), `app_name`, `category`, `started_at`, `duration_minutes`, `duration_seconds`, `notes`, `created_at`, `updated_at` |

The tables above are split across migrations V1 (core records), V2 (expenses, shopping, and habits), and V3 (health, medicine, planning, study, and distraction records). Habit logs are now part of the Java schema; the remaining legacy tables below are still awaiting migration.

`events(start_at)` and `tasks(status, due_at)` have indexes. The migration uses `CREATE TABLE IF NOT EXISTS`, and Flyway baselines an existing non-empty database at version 0. This preserves existing Python-era rows and tables, but it does not transform them or make all legacy fields available in a fresh Java database. Do not point both old and new services at the same SQLite file while both are writing to it.

## Legacy schema awaiting migration

The previous FastAPI version has additional domain tables: `reminders`, `task_subtasks`, `goal_activities`, `browser_profiles`, `browser_activity`, `browser_tracking_control`, `activity_category_overrides`, `exams`, `exam_topics`, `reading_sessions`, `roadmaps`, `milestones`, `roadmap_items`, `check_ins`, `ai_interactions`, `recovery_actions`, `daily_reflections`, `devices`, `sync_records`, `routines`, and `audit_logs`. Their original definitions remain in `legacy/python-backend/app/models/entities.py` as a reference; they are not yet represented by Flyway migrations.

## Data migration plan

1. Add explicit Flyway migrations for all legacy tables and indexes.
2. Add a versioned migration utility that copies from a backup of the old SQLite database and validates row counts and foreign-key integrity.
3. Keep the original database untouched until the utility reports a successful dry run and verified import.
4. Switch the desktop startup path only after endpoint and data parity checks pass.
