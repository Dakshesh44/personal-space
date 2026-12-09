from __future__ import annotations
import json
from datetime import datetime, timezone
import boto3

class S3SyncStore:
    """Opaque encrypted-envelope storage. This service never encrypts/decrypts personal data."""
    def __init__(self, bucket: str, prefix: str = "sync"):
        self.bucket = bucket
        self.prefix = prefix.strip("/")
        self.s3 = boto3.client("s3")

    def put_envelope(self, device_id: str, record_id: str, version: int, envelope: dict):
        key = f"{self.prefix}/{device_id}/{record_id}/{version}.json"
        body = json.dumps(envelope, separators=(",", ":")).encode()
        self.s3.put_object(Bucket=self.bucket, Key=key, Body=body, ContentType="application/json", ServerSideEncryption="AES256")
        return {"key": key, "stored_at": datetime.now(timezone.utc).isoformat()}

    def get_envelope(self, key: str):
        obj = self.s3.get_object(Bucket=self.bucket, Key=key)
        return json.loads(obj["Body"].read())
