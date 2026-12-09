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

`events(start_at)` and `tasks(status, due_at)` have indexes. The migration uses `CREATE TABLE IF NOT EXISTS`, and Flyway baselines an existing non-empty database at version 0. This preserves existing Python-era rows and tables, but it does not transform them or make all legacy fields available in a fresh Java database. Do not point both old and new services at the same SQLite file while both are writing to it.

## Legacy schema awaiting migration

The previous FastAPI version has additional domain tables: `reminders`, `task_subtasks`, `goal_activities`, `plans`, `habits`, `medicine_records`, `health_logs`, `expenses`, `study_sessions`, `distraction_logs`, `browser_profiles`, `browser_activity`, `browser_tracking_control`, `activity_category_overrides`, `exams`, `exam_topics`, `reading_sessions`, `roadmaps`, `milestones`, `roadmap_items`, `check_ins`, `ai_interactions`, `recovery_actions`, `daily_reflections`, `devices`, `sync_records`, `routines`, `habit_logs`, and `audit_logs`. Their original definitions remain in `legacy/python-backend/app/models/entities.py` as a reference; they are not yet represented by Flyway migrations.

## Data migration plan

1. Add explicit Flyway migrations for all legacy tables and indexes.
2. Add a versioned migration utility that copies from a backup of the old SQLite database and validates row counts and foreign-key integrity.
3. Keep the original database untouched until the utility reports a successful dry run and verified import.
4. Switch the desktop startup path only after endpoint and data parity checks pass.
