from app.services.crypto import decrypt_json, encrypt_json, generate_key


def test_round_trip_and_tamper_detection():
    key = generate_key()
    payload = {"record_id": "123", "category": "medicine", "status": "taken"}
    encrypted = encrypt_json(payload, key)
    assert decrypt_json(encrypted, key) == payload

    bad = encrypted.ciphertext[:-2] + "xx"
    encrypted_bad = type(encrypted)(ciphertext=bad, nonce=encrypted.nonce)
    try:
        decrypt_json(encrypted_bad, key)
    except Exception:
        pass
    else:
        raise AssertionError("Tampering must fail authentication")
