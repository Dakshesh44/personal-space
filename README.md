# Personal Space

Personal Space is a local-first Windows organizer with a Flutter desktop client, a Spring Boot API, and SQLite storage. The API is designed to bind to loopback and requires an `X-API-Key` on data routes.

## Stack

- **Desktop:** Flutter and Dart for Windows
- **API:** Java 21 and Spring Boot 4.2
- **Persistence:** SQLite, JDBC, and Flyway migrations
- **Optional AI runtime:** Ollama (the Spring API integration is still being migrated)
- **Deployment:** Docker Compose; Terraform files describe a future AWS sync foundation

## Quick start

Install JDK 21 and Maven 3.9 or newer. Set a private local API key, then start the service:

```powershell
$env:PERSONAL_SPACE_LOCAL_API_KEY = "replace-with-a-long-random-value"
cd backend
mvn spring-boot:run
```

The API listens on `http://127.0.0.1:8000`. The Flutter client stores the same key in Windows Credential Manager. To run the desktop app:

```powershell
cd personal_space_app
flutter run -d windows
```

For container deployment, set `PERSONAL_SPACE_LOCAL_API_KEY` in the environment and run `docker compose up --build -d`. Compose publishes the API on loopback and stores its database in a persistent Docker volume. The optional Ollama container is in the `ai` profile; AI endpoints are not yet ported to Spring Boot.

## API and persistence

The current Java API implements health/readiness and CRUD for tasks, goals, events, notes, and projects. Request and response fields use `snake_case`. See [API documentation](docs/API.md) and the checked-in [OpenAPI contract](docs/openapi.yaml).

The migration creates or reuses the core SQLite tables with Flyway. Existing Python-era tables and data are kept in place; Flyway baselines a non-empty database instead of replacing it. This is not yet a complete schema or data migration for all legacy features. See [database schema and migration status](docs/DATA_MODEL.md).

## Project docs

- [Architecture](docs/ARCHITECTURE.md) and [system diagram](docs/system_design.svg)
- [API contract](docs/API.md) and [OpenAPI](docs/openapi.yaml)
- [Database schema](docs/DATA_MODEL.md)
- [Development and tests](docs/DEVELOPMENT.md)
- [Security notes](docs/SECURITY.md)

## Build and test

```powershell
cd backend
mvn clean verify
```

```powershell
cd personal_space_app
flutter analyze
flutter test
```

The Spring Boot test suite covers authentication, health response shape, and resource request validation. Flutter tests cover the desktop client. CI runs both suites on pushes and pull requests.

## Migration status

This repository is in the middle of the Python-to-Java backend migration. The former FastAPI implementation remains under `legacy/python-backend` as a behavior reference while the Spring API is brought to feature parity. The Flutter app is configured to launch the Java service when its jar is built, but workflows that rely on unported AI, analytics, reminders, screen-time, study, sync, roadmap, exam, or browser-activity endpoints are not yet complete on Java. A local Git repository is initialized; its GitHub remote is pending the target owner, visibility, and GitHub authentication.
