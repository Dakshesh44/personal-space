# Spring Boot API

The active backend is Java 21 / Spring Boot 4.2. Build and run it from this directory:

```powershell
$env:PERSONAL_SPACE_LOCAL_API_KEY = "replace-with-a-long-random-value"
mvn spring-boot:run
```

Run `mvn clean verify` to build and test. Endpoint and schema coverage is documented in `../docs/API.md` and `../docs/DATA_MODEL.md`.
