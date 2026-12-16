from __future__ import annotations

import hashlib
import hmac
import base64
from datetime import datetime, timedelta, timezone

import jwt
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerifyMismatchError

_password_hasher = PasswordHasher(time_cost=3, memory_cost=65536, parallelism=4)

JWT_ALGORITHM = "HS256"


def hash_password(password: str) -> str:
    return _password_hasher.hash(password)


def verify_password(password: str, password_hash: str) -> bool:
    try:
        return _password_hasher.verify(password_hash, password)
    except (VerifyMismatchError, InvalidHashError):
        return False


def create_access_token(
    *, user_id: int, business_id: int, secret: str, expires_minutes: int
) -> str:
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user_id),
        "bid": business_id,
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(minutes=expires_minutes)).timestamp()),
    }
    return jwt.encode(payload, secret, algorithm=JWT_ALGORITHM)


def decode_access_token(token: str, secret: str) -> dict:
    return jwt.decode(token, secret, algorithms=[JWT_ALGORITHM])


def verify_standard_webhook(
    *,
    secret: str,
    webhook_id: str | None,
    webhook_timestamp: str | None,
    webhook_signature: str | None,
    payload: bytes,
    tolerance_seconds: int = 300,
    now: datetime | None = None,
) -> bool:
    """Verify a Standard Webhooks signature (used by Pey).

    Signed content is ``{webhook_id}.{timestamp}.{raw_body}``. The secret may be
    prefixed with ``whsec_`` and is base64-encoded. The signature header may
    contain several space-separated ``v1,<base64>`` entries.
    """
    if not secret or not webhook_id or not webhook_timestamp or not webhook_signature:
        return False
    try:
        timestamp = int(webhook_timestamp)
    except ValueError:
        return False
    current = int((now or datetime.now(timezone.utc)).timestamp())
    if abs(current - timestamp) > tolerance_seconds:
        return False

    raw_secret = secret[6:] if secret.startswith("whsec_") else secret
    try:
        key = base64.b64decode(raw_secret, validate=True)
    except Exception:
        key = raw_secret.encode("utf-8")

    signed_content = f"{webhook_id}.{webhook_timestamp}.".encode("utf-8") + payload
    expected = base64.b64encode(hmac.new(key, signed_content, hashlib.sha256).digest()).decode()

    for entry in webhook_signature.split():
        parts = entry.split(",", 1)
        if len(parts) == 2 and parts[0] == "v1" and hmac.compare_digest(parts[1], expected):
            return True
    return False
