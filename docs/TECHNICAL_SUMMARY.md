# Technical summary

Personal Space is a Windows-first personal organizer. Its client is Flutter/Dart. The backend migration target is Java 21 with Spring Boot 4.2, Spring JDBC, Flyway and SQLite. The API is designed for loopback use and protects data routes with `X-API-Key`.

The Spring Boot implementation currently provides readiness checks and CRUD for tasks, goals, events, notes and projects. The previous FastAPI implementation remains under `legacy/python-backend` as a migration reference, and much of the Flutter app still calls features that do not yet exist in Java. Local AI, browser activity, advanced analytics, reminders, study/exam workflows, roadmaps, sync, and complete legacy-schema migration are outstanding.

Docker Compose builds the Java API and persists its database. Terraform contains a future AWS S3/Cognito sync foundation; production cloud synchronization is not connected. See [architecture](ARCHITECTURE.md), [API coverage](API.md), and [schema status](DATA_MODEL.md).
