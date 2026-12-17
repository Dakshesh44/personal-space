# Personal Space

Personal Space is a Windows app for keeping tasks, goals, events, notes, and projects in one place. It uses Flutter for the desktop app, Spring Boot for the API, and SQLite to keep your data on your computer. The API only listens on your PC and needs an `X-API-Key` for data requests.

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

The Java API handles tasks, goals, events, notes, projects, expenses, shopping items, habits, health and medicine records, plans, study sessions, and app-use logs. It also tracks habit streaks and study activity. Request and response fields use `snake_case`. See the [API guide](docs/API.md) and [OpenAPI file](docs/openapi.yaml).

## Day-to-day tools

- **Expenses:** add what you spend and see the monthly total and top category.
- **Shopping list:** add items, include a quantity, and check them off when you buy them.
- **Habits:** add a habit, check in, and see your streak in Goals.
- **Health and study:** save health or medicine notes and see your study activity.

Your data stays in the local database. Expense totals only include what you enter here; the app doesn't connect to your bank.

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

We're moving the backend from Python to Java. The old FastAPI code stays in `legacy/python-backend` for reference. AI, reminders, screen-time, sync, roadmaps, exams, and browser activity still need to be moved over. This GitHub repo is private; leave it private.
