#!/usr/bin/env python3
"""Create or restore a password-protected Personal Space SQLite backup.

The backup format uses scrypt for password-based key derivation and AES-256-GCM.
It is intended for local/manual backups; cloud sync remains client-side encrypted.
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import json
import os
import sqlite3
import getpass
import tempfile
from pathlib import Path

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

MAGIC = b"PSBACKUP1\n"
AAD = b"personal-space-backup-v1"


def key(password: str, salt: bytes) -> bytes:
    return hashlib.scrypt(password.encode(), salt=salt, n=2**14, r=8, p=1, dklen=32)


def create(db_path: Path, out_path: Path, password: str) -> None:
    if db_path.resolve() == out_path.resolve():
        raise ValueError("Backup output must be different from the database file")
    raw = db_path.read_bytes()
    salt = os.urandom(16)
    nonce = os.urandom(12)
    cipher = AESGCM(key(password, salt)).encrypt(nonce, raw, AAD)
    envelope = {"version": 1, "salt": base64.b64encode(salt).decode(), "nonce": base64.b64encode(nonce).decode(), "ciphertext": base64.b64encode(cipher).decode()}
    _atomic_write(out_path, MAGIC + json.dumps(envelope, separators=(",", ":")).encode())


def restore(backup_path: Path, out_path: Path, password: str) -> None:
    if backup_path.resolve() == out_path.resolve():
        raise ValueError("Restore output must be different from the backup file")
    raw = backup_path.read_bytes()
    if not raw.startswith(MAGIC):
        raise ValueError("Not a Personal Space backup")
    env = json.loads(raw[len(MAGIC):])
    salt = base64.b64decode(env["salt"])
    nonce = base64.b64decode(env["nonce"])
    cipher = base64.b64decode(env["ciphertext"])
    plain = AESGCM(key(password, salt)).decrypt(nonce, cipher, AAD)
    _atomic_write(out_path, plain)


def _atomic_write(path: Path, data: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    descriptor, temporary = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    try:
        with os.fdopen(descriptor, "wb") as target:
            target.write(data)
            target.flush()
            os.fsync(target.fileno())
        Path(temporary).replace(path)
    except Exception:
        Path(temporary).unlink(missing_ok=True)
        raise


def main(argv: list[str] | None = None) -> None:
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="command", required=True)
    c = sub.add_parser("create"); c.add_argument("db"); c.add_argument("output")
    r = sub.add_parser("restore"); r.add_argument("backup"); r.add_argument("output")
    a = ap.parse_args(argv)
    password = getpass.getpass("Backup password: ")
    if a.command == "create":
        if password != getpass.getpass("Confirm password: "):
            ap.error("passwords do not match")
        create(Path(a.db), Path(a.output), password)
    else:
        restore(Path(a.backup), Path(a.output), password)


if __name__ == "__main__":
    main()
