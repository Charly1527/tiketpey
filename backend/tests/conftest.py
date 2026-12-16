from __future__ import annotations

import base64
import hashlib
import hmac
import json
import time
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app.core.config import Settings
from app.main import create_app

WEBHOOK_KEY = b"tikepay-test-webhook-secret-32b!!!"
WEBHOOK_SECRET = "whsec_" + base64.b64encode(WEBHOOK_KEY).decode()


def sign_webhook(
    payload: dict,
    *,
    webhook_id: str = "msg_test_1",
    secret: str = WEBHOOK_SECRET,
    timestamp: int | None = None,
) -> tuple[bytes, dict[str, str]]:
    body = json.dumps(payload, separators=(",", ":")).encode("utf-8")
    ts = str(timestamp if timestamp is not None else int(time.time()))
    raw_secret = secret[6:] if secret.startswith("whsec_") else secret
    try:
        key = base64.b64decode(raw_secret, validate=True)
    except Exception:
        key = raw_secret.encode()
    signed = f"{webhook_id}.{ts}.".encode() + body
    signature = base64.b64encode(hmac.new(key, signed, hashlib.sha256).digest()).decode()
    headers = {
        "webhook-id": webhook_id,
        "webhook-timestamp": ts,
        "webhook-signature": f"v1,{signature}",
        "content-type": "application/json",
    }
    return body, headers


def make_settings(tmp_path: Path, **overrides) -> Settings:
    db_path = tmp_path / "test.db"
    values = dict(
        app_env="test",
        database_url=f"sqlite:///{db_path}",
        jwt_secret="test-secret-key-with-more-than-32-characters",
        pey_mock=True,
        pey_api_key="",
        pey_webhook_secret=WEBHOOK_SECRET,
        rate_limit_per_minute=10000,
        auth_rate_limit_per_minute=1000,
    )
    values.update(overrides)
    return Settings(**values)


@pytest.fixture
def app(tmp_path):
    application = create_app(make_settings(tmp_path))
    yield application
    application.state.db.drop_all()


@pytest.fixture
def client(app):
    with TestClient(app) as test_client:
        yield test_client


@pytest.fixture
def auth(client):
    def _register(
        email: str = "duena@tikepay.mx",
        business_name: str = "Taquería Doña Rosa",
        business_type: str = "Taquería",
        name: str = "Rosa",
        password: str = "secreto123",
    ) -> dict:
        response = client.post(
            "/api/auth/register",
            json={
                "business_name": business_name,
                "business_type": business_type,
                "name": name,
                "email": email,
                "password": password,
            },
        )
        assert response.status_code == 201, response.text
        data = response.json()
        headers = {"Authorization": f"Bearer {data['access_token']}"}
        return {"data": data, "headers": headers}

    return _register


@pytest.fixture
def session(app):
    db = app.state.db.session()
    try:
        yield db
    finally:
        db.close()
