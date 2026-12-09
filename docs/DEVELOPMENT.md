# Development and deployment

## Requirements

- JDK 21
- Maven 3.9+
- Flutter SDK with Windows desktop support for the client
- Docker Desktop for container builds

## Run the Spring Boot API locally

```powershell
$env:PERSONAL_SPACE_LOCAL_API_KEY = "replace-with-a-long-random-value"
cd backend
mvn spring-boot:run
```

The API binds to `127.0.0.1:8000`. The default database is `backend/personal_space.sqlite3` when launched from the backend directory. Override the path with `PERSONAL_SPACE_DB_PATH`.

## Verify

```powershell
cd backend
mvn clean verify
```

```powershell
cd personal_space_app
flutter analyze
flutter test
```

The Java tests exercise health/readiness, API-key enforcement, task creation, unknown resource handling, and field validation. The Flutter suite checks client workflows; it does not establish parity for routes that have not yet moved to Java.

## Run with Docker Compose

From the repository root:

```powershell
$env:PERSONAL_SPACE_LOCAL_API_KEY = "replace-with-a-long-random-value"
docker compose up --build -d
```

Compose builds a Java 21 runtime image, binds the host port to `127.0.0.1:8000`, persists SQLite in a named volume, and checks database readiness. To start the optional Ollama container, use `docker compose --profile ai up --build -d`; the Spring API does not call Ollama yet.

## Windows app startup

The app's native startup helper looks for `backend/target/personal-space-api.jar` above the Flutter executable and launches it with Java. Build the jar first:

```powershell
cd backend
mvn package
```

Install Java 21 or newer on the user's machine. The app passes the saved API key to the Java process environment, not its command line. Startup logs are written under `%LOCALAPPDATA%\Personal Space\logs\backend-startup.log`.

## GitHub Actions

The CI workflow builds and tests the Java API and analyzes/tests the Flutter app on pushes and pull requests. GitHub publishing still requires creating a remote repository and connecting this local checkout.
