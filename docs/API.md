# REST API

Base URL: `http://127.0.0.1:8000/api/v1`. The complete machine-readable contract for the Java endpoints is in [openapi.yaml](openapi.yaml).

## Authentication and errors

Send `X-API-Key: <local key>` on all routes other than health checks. Set the key with `PERSONAL_SPACE_LOCAL_API_KEY`; an empty key causes protected requests to fail closed. Health endpoints return `200` without authentication. Data fields use `snake_case` JSON. Errors use `application/problem+json` with `status`, `title`, and `detail` (validation errors also include field-level `errors`).

## Implemented Java routes

| Method | Route | Behavior |
|---|---|---|
| GET | `/health` | Liveness check |
| GET | `/health/ready` | Database readiness check |
| GET | `/{resource}` | List up to 500 records |
| GET | `/{resource}/{id}` | Fetch one record |
| POST | `/{resource}` | Create a record |
| PATCH | `/{resource}/{id}` | Update supplied fields |
| DELETE | `/{resource}/{id}` | Delete, soft-delete events, archive projects |

`resource` is currently one of `tasks`, `goals`, `events`, `notes`, `projects`, `expenses`, `shopping_items`, `habits`, `health-logs`, `medicine`, `plans`, `study`, or `distractions`. Each supports an explicit field allowlist. Unknown resources and fields return 404 and 400 respectively. List limits default to 100.

Habit-specific routes:

| Method | Route | Behavior |
|---|---|---|
| GET | `/habits/{habit_id}/logs` | List completion logs |
| POST | `/habits/{habit_id}/logs` | Record a completion (`habit_id` matching the path, `completed_at`, optional `note`) |
| GET | `/habits/{habit_id}/streak` | Return current streak, longest streak, and completed days |
| GET | `/analytics/study-dashboard?days=28` | Return daily focus and completed-task totals plus subject summaries (`days` from 1 to 365) |
| DELETE | `/distractions` | Clear saved app activity logs |

Create and update field allowlists:

| Resource | Fields |
|---|---|
| `tasks` | `title`, `description`, `status`, `priority`, `planned_minutes`, `due_at`, `actual_minutes`, `project_id`, `goal_id`, `roadmap_item_id` |
| `goals` | `title`, `description`, `period`, `target_date`, `parent_goal_id`, `status` |
| `events` | `title`, `category`, `start_at`, `end_at`, `recurrence`, `recurrence_end`, `duration_minutes`, `status`, `source_device_id`, `privacy_class`, `notes` |
| `notes` | `title`, `body`, `privacy_class`, `goal_id`, `roadmap_item_id`, `task_id` |
| `projects` | `name`, `description`, `status` |
| `expenses` | `title`, `amount`, `currency`, `category`, `spent_at`, `notes` |
| `shopping_items` | `title`, `quantity`, `category`, `status`, `notes` |
| `habits` | `name`, `cadence`, `active` |
| `health-logs` | `logged_at`, `metric`, `value`, `unit`, `notes`, `privacy_class` |
| `medicine` | `medicine_name`, `scheduled_at`, `taken_at`, `status`, `dose`, `notes`, `privacy_class` |
| `plans` | `title`, `planned_start`, `planned_end`, `planned_minutes`, `linked_task_id`, `category`, `status` |
| `study` | `subject`, `started_at`, `ended_at`, `duration_minutes`, `notes`, `goal_id`, `roadmap_item_id`, `task_id` |
| `distractions` | `app_name`, `category`, `started_at`, `duration_minutes`, `duration_seconds`, `notes` |

Create requires `title` for tasks, goals, events, notes, plans, and expenses; goals also require `period`, events require `start_at`, and projects and habits require `name`. Health logs require `metric` and `logged_at`; medicine records require `medicine_name`; study sessions require `subject` and `started_at`; distractions require `app_name` and `started_at`. Expenses require a positive `amount` and `spent_at`; an optional currency code must be three characters long. Habit logs require a matching `habit_id` and non-empty `completed_at`.

Habits support `daily`, `weekdays`, and `weekends` cadence. Streaks count only the days that match the habit's cadence.

Example:

```http
POST /api/v1/tasks
X-API-Key: your-local-key
Content-Type: application/json

{"title":"Review notes","status":"todo","priority":"high"}
```

## Legacy API coverage still to port

The Java service now supports reminders, task subtasks, goal activity and progress, roadmaps and recovery, check-ins, exams and topics, focus sessions, weekly reviews, search, and activity summaries for recorded application usage. The desktop app handles AI requests through its configured model provider.

Browser extension activity collection, device synchronization, import/export, and the older server-side AI routes remain unimplemented in Java. Browser activity summaries currently contain no collected website segments. The Windows launcher uses `backend/target/personal-space-api-v2.jar` after running Maven package.

The browser extension also depends on profile-token endpoints that are not part of the current Java contract. Do not pair it against the Java service until that API is ported.
