# Personal Space for Windows

Personal Space for Windows is a Flutter desktop client for the local API.

## Run

1. Install Java 21 and Maven 3.9+.
2. Set `PERSONAL_SPACE_LOCAL_API_KEY` in the environment and start the Spring Boot API from `../backend` using `mvn spring-boot:run`.
3. Run `flutter run -d windows` from this directory.
4. On first launch, use `http://127.0.0.1:8000` and the same API key. The key is stored in Windows Credential Manager.

To build a self-starting development setup, build the backend jar with `mvn package` from `../backend`. The Windows runner searches the repository for `backend/target/personal-space-api.jar` and launches it when the API is not already running. Java must be installed on the computer that runs the app.

Release builds:

```powershell
flutter build windows --release
```

Distribute the complete Flutter Release folder and the matching Spring Boot jar in the project layout; the jar is not bundled inside the Flutter executable. Startup logs are written to `%LOCALAPPDATA%\Personal Space\logs\backend-startup.log`.

## Current API coverage

The Spring Boot migration currently supports core task, goal, event, note, and project CRUD plus health checks. Other screens and flows in the Flutter application still depend on API routes awaiting migration. See [API migration status](../docs/API.md).

## Check the client

```powershell
flutter analyze
flutter test
```
