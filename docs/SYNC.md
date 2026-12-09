# Sync protocol

Personal Space uses an offline-first queue. Devices create records locally, encrypt the record payload, then upload opaque envelopes.

## Envelope

```json
{
  "record_id": "uuid",
  "operation": "upsert",
  "version": 3,
  "encrypted_payload": "..."
}
```

The encrypted payload uses AES-256-GCM with the associated data `personal-space-v1`. The payload contains the nonce, ciphertext, authentication tag and envelope version.

## Conflict rule

Versions are monotonically increasing per logical record:

- no existing version → accept
- lower version → reject as stale
- equal version → reject as duplicate/idempotent replay
- higher version → accept as the newest candidate

This is intentionally not a blind field-level merge. A later sync layer can define domain-specific merges for notes, tasks, plans, etc.

The push response keeps the `accepted` record-ID list for compatibility and also returns `accepted_records`, containing the exact `{record_id, version}` pairs accepted by the server. Clients should remove only those exact versions from their durable outbox; rejected and unacknowledged versions remain queued for retry or resolution.

## Current limitation

The current FastAPI sync store is a local development/reference implementation. AWS production transport, identity-bound authorization, device registration and background synchronization still need to be implemented.
