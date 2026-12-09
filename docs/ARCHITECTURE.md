# Architecture

## Current target architecture

```mermaid
flowchart LR
  Flutter[Flutter Windows desktop] -->|HTTP on loopback, X-API-Key| API[Spring Boot 4.2 API\nJava 21]
  Browser[Optional browser extension] -. feature port pending .-> API
  API --> JDBC[Spring JDBC]
  JDBC --> DB[(SQLite file\nFlyway migrations)]
  API -. not yet integrated .-> Ollama[Local Ollama]
  API -. future encrypted sync .-> AWS[AWS S3 + Cognito\nTerraform foundation]
```

## Boundaries

- The desktop client owns user interaction and keeps the API key in Windows Credential Manager.
- The API binds to `127.0.0.1` by default. Container deployments bind inside the container and publish only on host loopback through Compose.
- The API authenticates data routes with a constant-time `X-API-Key` comparison. Health endpoints are public for startup and orchestration checks.
- SQLite is the local persistence layer. Flyway owns schema changes for Java-managed installations.
- AI, browser activity, advanced analytics, reminders, study/exam workflows, roadmap logic, and encrypted sync have not yet been ported to Java.

## Migration boundary

The FastAPI source is retained under `legacy/python-backend` as a migration reference. Spring Boot source lives under `backend/src`. The Java service currently implements health/readiness and CRUD for tasks, goals, events, notes, and projects. The legacy database remains untouched where it already has tables, but a fresh Java database currently receives only the core schema. Existing data has not been copied to a new schema or checked for parity.

## Operational flow

1. Start the service with a non-empty `PERSONAL_SPACE_LOCAL_API_KEY`.
2. Spring Boot applies Flyway migrations and opens SQLite.
3. The desktop app checks `/api/v1/health` and `/api/v1/health/ready`.
4. Data requests include `X-API-Key`; JSON uses `snake_case` names.

See [deployment and development instructions](DEVELOPMENT.md), [API coverage](API.md), and the [data model](DATA_MODEL.md).
