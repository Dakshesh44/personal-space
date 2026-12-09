# Project roadmap

Personal Space is a Windows-first Flutter application. The active backend is migrating from FastAPI to Spring Boot. Feature parity and data compatibility are the release gates for calling this migration complete.

## Current implementation

- Flutter/Dart Windows desktop client
- Java 21 / Spring Boot 4.2 API with local API-key authentication
- SQLite and a first Flyway migration for core tasks, goals, events, notes, and projects
- Docker Compose and GitHub Actions CI definitions
- FastAPI source and tests retained under `legacy/python-backend` for reference

## Migration work remaining

1. Add Flyway migrations for every legacy table and index.
2. Implement an idempotent backup-first import from the existing SQLite file and verify row counts, references, and values.
3. Port all legacy route groups: reminders, subtasks, goal progress, plans, timeline/analytics, health, study, habits, screen-time, browser activity, sync, AI/Ollama, roadmaps, routines, exams, and import/export.
4. Add service and repository layers plus unit and API contract tests for every route and important business rule.
5. Point every Flutter screen and the browser extension at the Java contract; add integration tests and handle API errors consistently.
6. Test clean database creation, upgrade, backup/restore, Windows app auto-start, and Docker deployment.
7. Build and verify the signed Windows release and publish the source to the selected GitHub owner/repository.

## Validation commands

```powershell
cd backend
mvn clean verify
```

```powershell
cd personal_space_app
flutter analyze
flutter test
```

The migration is not complete until the legacy workflows and data pass these checks against the Java backend. Production AWS sync, app signing, and mobile support remain separate follow-up work.
