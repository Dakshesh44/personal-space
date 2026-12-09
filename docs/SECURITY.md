# Security Model

## Threat model

Protect personal records against accidental cloud disclosure, unauthorized local API access, and leaked application credentials. This project is not yet a certified medical or security product.

## Rules implemented/foundational

- SQLite is local by default.
- Local API binds to loopback by default.
- Spring API data routes use a constant-time API key comparison; health checks are public for startup probes.
- The API rejects protected requests when no local API key is configured; no usable API-key default is shipped.
- Docker Compose binds the API to loopback and requires an explicitly configured key.
- Sync payloads are designed as opaque encrypted envelopes.
- AES-256-GCM provides confidentiality and integrity for payloads.
- The cloud layer should never receive plaintext personal records.
- Ollama must remain local and must not be exposed to the public internet.
- Secrets and local databases are excluded from Git.

## Key management still required

The production client needs platform secure storage/keystore integration for the AES key. A key must not be committed to the repository, stored in ordinary preferences, or uploaded to S3.

## Medical/privacy boundary

Medicine and health records are sensitive. The app may log them, but analytics and AI should remain descriptive rather than diagnostic. Any future clinical features would need a separate compliance/security review.

## Screen-time activity

Windows screen-time tracking is off by default and requires the user to turn it
on in Analytics. While enabled, the desktop client samples the foreground
application name and window title and stores those values in the local
`distraction_logs` table. It does not capture screenshots, keystrokes, or
browser history. The user can turn off title storage and clear all saved screen
activity in Analytics. Window titles can still contain sensitive information,
so this data should be treated as private.

The browser activity extension is separately installed and configured per
browser profile. It records active website hostnames and durations only; it
does not store page titles, URL paths, query strings, page content, keystrokes,
or screenshots. It pauses when the browser loses focus or the system is idle,
and users can pause it from the extension popup or clear saved activity in
Analytics. The local API key is used once during profile pairing; the service
returns a random profile-specific token that is stored by the extension. That
token can submit activity only for its registered profile and read whether
browser tracking is enabled. The API address is restricted to loopback. Treat
the profile token as a private local credential.

Windows reminders use the current user's Task Scheduler session to reopen the
app at the scheduled time. They require the user to remain signed in; the app
cannot guarantee alarms while Windows is shut down, signed out, or unable to
wake from its current power state. No reminder payload is sent to a cloud
service by this feature.

## Local encrypted backups

`scripts/encrypted_backup.py` provides manual password-protected SQLite backups. The backup uses scrypt to derive a 256-bit key and AES-256-GCM for authenticated encryption. The password is entered through a hidden terminal prompt, not a command-line argument, and output is written atomically.

Example:

```bash
python3 scripts/encrypted_backup.py create ./personal_space.sqlite3 ./personal-space-backup.psb
python3 scripts/encrypted_backup.py restore ./personal-space-backup.psb ./restored.sqlite3
```

This is separate from AWS synchronization. AWS should receive only client-side encrypted sync envelopes, not the SQLite database or plaintext backup.

## Device identity

The legacy FastAPI service has a device registry and heartbeat endpoint. Device IDs are application-generated identifiers; public keys can be registered for future device-authenticated transport. These routes are not yet ported to Spring Boot. Keep the local API bound to loopback.

## Additional controls implemented

- Java API data routes require an API key; public health probes expose service/readiness status only.
- Cloud storage adapter treats sync records as opaque encrypted envelopes.
- S3 infrastructure blocks public access and enables versioning/server-side encryption.
- Export excludes medicine and health records unless explicitly requested.
- Audit events record lifecycle actions without storing sensitive payload contents.
- Local AI instructions prohibit diagnosis and unsupported sensitive inferences.
