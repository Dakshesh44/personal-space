import base64
import json
import os
from dataclasses import dataclass
from typing import Any

from cryptography.hazmat.primitives.ciphers.aead import AESGCM


@dataclass(frozen=True)
class EncryptedPayload:
    ciphertext: str
    nonce: str
    version: int = 1


def generate_key() -> bytes:
    return AESGCM.generate_key(bit_length=256)


def encrypt_json(payload: Any, key: bytes, *, aad: bytes = b"personal-space-v1") -> EncryptedPayload:
    if len(key) != 32:
        raise ValueError("AES-256 key must be exactly 32 bytes")
    nonce = os.urandom(12)
    plaintext = json.dumps(payload, separators=(",", ":"), sort_keys=True).encode("utf-8")
    ciphertext = AESGCM(key).encrypt(nonce, plaintext, aad)
    return EncryptedPayload(
        ciphertext=base64.urlsafe_b64encode(ciphertext).decode("ascii"),
        nonce=base64.urlsafe_b64encode(nonce).decode("ascii"),
    )


def decrypt_json(encrypted: EncryptedPayload, key: bytes, *, aad: bytes = b"personal-space-v1") -> Any:
    if len(key) != 32:
        raise ValueError("AES-256 key must be exactly 32 bytes")
    ciphertext = base64.urlsafe_b64decode(encrypted.ciphertext.encode("ascii"))
    nonce = base64.urlsafe_b64decode(encrypted.nonce.encode("ascii"))
    plaintext = AESGCM(key).decrypt(nonce, ciphertext, aad)
    return json.loads(plaintext.decode("utf-8"))
