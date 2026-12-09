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

`resource` is currently one of `tasks`, `goals`, `events`, `notes`, or `projects`. Each supports an explicit field allowlist. Unknown resources and fields return 404 and 400 respectively. List limits default to 100.

Create and update field allowlists:

| Resource | Fields |
|---|---|
| `tasks` | `title`, `description`, `status`, `priority`, `planned_minutes`, `due_at`, `actual_minutes`, `project_id`, `goal_id`, `roadmap_item_id` |
| `goals` | `title`, `description`, `period`, `target_date`, `parent_goal_id`, `status` |
| `events` | `title`, `category`, `start_at`, `end_at`, `recurrence`, `recurrence_end`, `duration_minutes`, `status`, `source_device_id`, `privacy_class`, `notes` |
| `notes` | `title`, `body`, `privacy_class`, `goal_id`, `roadmap_item_id`, `task_id` |
| `projects` | `name`, `description`, `status` |

Create requires `title` for tasks, goals, events and notes; goals also require `period`, events require `start_at`, and projects require `name`.

Example:

```http
POST /api/v1/tasks
X-API-Key: your-local-key
Content-Type: application/json

{"title":"Review notes","status":"todo","priority":"high"}
```

## Legacy API coverage still to port

The previous FastAPI service also exposes reminders, task subtasks, goal activities/progress, plans, timeline and analytics, expenses, medicine and health logs, habits and logs, study/focus/reading sessions, screen-time and browser activity, devices, sync, AI, roadmaps, check-ins, routines, search, import/export, audit, exams, and exam topics. Those endpoints are not implemented in Java yet. The Flutter UI still contains workflows that call them, so those workflows are not ready against the Spring service.

The browser extension also depends on profile-token endpoints that are not part of the current Java contract. Do not pair it against the Java service until that API is ported.
