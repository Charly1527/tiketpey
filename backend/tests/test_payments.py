from __future__ import annotations

import base64
import json
import time
from datetime import timedelta

from app.models.models import Payment, Sale, utcnow
from app.services.pey_client import ProviderQr, ProviderTransaction, PeyError
from conftest import WEBHOOK_SECRET, sign_webhook


def products_by_name(client, headers):
    return {p["name"]: p for p in client.get("/api/products", headers=headers).json()}


def create_sale(client, headers, items):
    response = client.post("/api/sales", headers=headers, json={"items": items})
    assert response.status_code == 201, response.text
    return response.json()


def create_payment(client, headers, sale_id, key=None):
    extra = {"Idempotency-Key": key} if key else {}
    return client.post(
        "/api/payments", headers={**headers, **extra}, json={"sale_id": sale_id}
    )


def test_sale_uses_server_catalog_prices_and_free_concepts(client, auth):
    headers = auth()["headers"]
    catalog = products_by_name(client, headers)
    sale = create_sale(
        client,
        headers,
        [
            {"product_id": catalog["Café"]["id"], "quantity": 2, "unit_price_cents": 1},
            {"product_id": catalog["Concha"]["id"], "quantity": 3},
            {"concept": "Propina especial", "quantity": 1, "unit_price_cents": 5000},
        ],
    )
    assert sale["total_cents"] == 2 * 2500 + 3 * 1500 + 5000
    assert sale["status"] == "draft"
    concepts = [(i["concept"], i["quantity"], i["unit_price_cents"], i["subtotal_cents"]) for i in sale["items"]]
    assert ("Café", 2, 2500, 5000) in concepts
    assert ("Propina especial", 1, 5000, 5000) in concepts
    assert sale["folio"].startswith("T")


def test_sale_validation(client, auth):
    headers = auth()["headers"]
    catalog = products_by_name(client, headers)
    no_price = client.post(
        "/api/sales",
        headers=headers,
        json={"items": [{"concept": "Libre", "quantity": 1}]},
    )
    assert no_price.status_code == 422
    zero_total = client.post(
        "/api/sales",
        headers=headers,
        json={"items": [{"concept": "Cortesía", "quantity": 1, "unit_price_cents": 0}]},
    )
    assert zero_total.status_code == 422
    foreign = client.post(
        "/api/sales",
        headers=headers,
        json={"items": [{"product_id": 99999, "quantity": 1}]},
    )
    assert foreign.status_code == 404
    assert catalog


def test_full_mock_payment_flow_and_idempotency(client, auth):
    headers = auth()["headers"]
    catalog = products_by_name(client, headers)
    sale = create_sale(
        client,
        headers,
        [
            {"product_id": catalog["Café"]["id"], "quantity": 2},
            {"product_id": catalog["Concha"]["id"], "quantity": 3},
            {"product_id": catalog["Agua"]["id"], "quantity": 1},
        ],
    )
    assert sale["total_cents"] == 11500

    first = create_payment(client, headers, sale["id"], key="checkout-1")
    assert first.status_code == 201, first.text
    payment = first.json()
    assert payment["status"] == "pending"
    assert payment["expected_amount_cents"] == 11500
    assert payment["provider_mode"] == "mock"
    assert payment["qr_string"]
    assert payment["reference"].isdigit() and 1 <= len(payment["reference"]) <= 7

    replay = create_payment(client, headers, sale["id"], key="checkout-1")
    assert replay.status_code == 200
    assert replay.json()["id"] == payment["id"]

    active = create_payment(client, headers, sale["id"])
    assert active.status_code == 200
    assert active.json()["id"] == payment["id"]

    conflict = create_payment(client, headers, sale["id"], key="checkout-2")
    assert conflict.status_code == 200
    assert conflict.json()["id"] == payment["id"]

    poll = client.get(f"/api/payments/{payment['id']}", headers=headers)
    assert poll.status_code == 200
    assert poll.json()["status"] == "pending"

    simulated = client.post(
        f"/api/payments/{payment['id']}/simulate-paid", headers=headers, json={}
    )
    assert simulated.status_code == 200, simulated.text
    paid = simulated.json()
    assert paid["status"] == "paid"
    assert paid["confirmed_at"] is not None
    assert paid["provider_transaction_id"]

    sale_after = client.get(f"/api/sales/{sale['id']}", headers=headers).json()
    assert sale_after["status"] == "paid"
    assert sale_after["payment_method"] == "codi"
    assert sale_after["confirmed_at"] is not None

    again = client.get(f"/api/payments/{payment['id']}", headers=headers)
    assert again.json()["status"] == "paid"

    # A paid sale cannot be charged again.
    new_payment = create_payment(client, headers, sale["id"])
    assert new_payment.status_code == 409

    receipt = client.get(f"/api/sales/{sale['id']}/receipt", headers=headers)
    assert receipt.status_code == 200
    body = receipt.json()
    assert body["confirmed"] is True
    assert body["folio"] == sale["folio"]
    assert "No es una factura fiscal" in body["disclaimer"]
    assert "No es una factura fiscal" in body["receipt_text"]
    assert "115.00" in body["receipt_text"]


def test_pending_transaction_does_not_confirm(client, auth):
    headers = auth()["headers"]
    catalog = products_by_name(client, headers)
    sale = create_sale(client, headers, [{"product_id": catalog["Taco"]["id"], "quantity": 2}])
    payment = create_payment(client, headers, sale["id"]).json()
    result = client.post(
        f"/api/payments/{payment['id']}/simulate-paid",
        headers=headers,
        json={"status": "PENDING"},
    ).json()
    assert result["status"] == "pending"
    assert client.get(f"/api/sales/{sale['id']}", headers=headers).json()["status"] == "pending"


def test_wrong_amount_goes_to_review_and_not_revenue(client, auth):
    headers = auth()["headers"]
    catalog = products_by_name(client, headers)
    sale = create_sale(client, headers, [{"product_id": catalog["Torta"]["id"], "quantity": 1}])
    payment = create_payment(client, headers, sale["id"]).json()
    result = client.post(
        f"/api/payments/{payment['id']}/simulate-paid",
        headers=headers,
        json={"amount_cents": 100},
    ).json()
    assert result["status"] == "review"
    sale_after = client.get(f"/api/sales/{sale['id']}", headers=headers).json()
    assert sale_after["status"] == "review"
    dashboard = client.get("/api/dashboard/today", headers=headers).json()
    assert dashboard["confirmed_revenue_cents"] == 0
    assert dashboard["sales_count"] == 0


def test_wrong_currency_goes_to_review(client, auth):
    headers = auth()["headers"]
    catalog = products_by_name(client, headers)
    sale = create_sale(client, headers, [{"product_id": catalog["Agua"]["id"], "quantity": 1}])
    payment = create_payment(client, headers, sale["id"]).json()
    result = client.post(
        f"/api/payments/{payment['id']}/simulate-paid",
        headers=headers,
        json={"currency": "USD"},
    ).json()
    assert result["status"] == "review"


def test_multiple_payments_go_to_review(client, app, auth):
    headers = auth()["headers"]
    catalog = products_by_name(client, headers)
    sale = create_sale(client, headers, [{"product_id": catalog["Café"]["id"], "quantity": 1}])
    payment = create_payment(client, headers, sale["id"]).json()
    paid = client.post(
        f"/api/payments/{payment['id']}/simulate-paid", headers=headers, json={}
    ).json()
    assert paid["status"] == "paid"
    second = client.post(
        f"/api/payments/{payment['id']}/simulate-paid", headers=headers, json={}
    ).json()
    assert second["status"] == "review"

    db = app.state.db.session()
    try:
        record = db.get(Payment, payment["id"])
        events = [e.event_type for e in record.events]
        assert "payment_review" in events
        review_events = [e for e in record.events if e.event_type == "payment_review"]
        assert review_events[-1].data["reason"] == "multiple_payments"
        sale_record = db.get(Sale, sale["id"])
        assert sale_record.status == "review"
    finally:
        db.close()
    dashboard = client.get("/api/dashboard/today", headers=headers).json()
    assert dashboard["confirmed_revenue_cents"] == 0


def test_cancel_and_late_payment_review(client, auth):
    headers = auth()["headers"]
    catalog = products_by_name(client, headers)
    sale = create_sale(client, headers, [{"product_id": catalog["Flauta"]["id"], "quantity": 1}])
    payment = create_payment(client, headers, sale["id"]).json()
    cancelled = client.post(f"/api/payments/{payment['id']}/cancel", headers=headers)
    assert cancelled.status_code == 200
    assert cancelled.json()["status"] == "cancelled"
    late = client.post(
        f"/api/payments/{payment['id']}/simulate-paid", headers=headers, json={}
    ).json()
    assert late["status"] == "review"


def test_expired_payment_is_not_paid(client, app, auth):
    headers = auth()["headers"]
    catalog = products_by_name(client, headers)
    sale = create_sale(client, headers, [{"product_id": catalog["Agua"]["id"], "quantity": 1}])
    payment = create_payment(client, headers, sale["id"]).json()

    db = app.state.db.session()
    try:
        record = db.get(Payment, payment["id"])
        record.expires_at = utcnow() - timedelta(seconds=1)
        record.last_checked_at = None
        db.commit()
    finally:
        db.close()

    polled = client.get(f"/api/payments/{payment['id']}", headers=headers).json()
    assert polled["status"] == "expired"
    assert client.get(f"/api/sales/{sale['id']}", headers=headers).json()["status"] == "expired"

    # A late payment on an expired QR must land in review, never in paid revenue.
    late = client.post(
        f"/api/payments/{payment['id']}/simulate-paid", headers=headers, json={}
    ).json()
    assert late["status"] == "review"


def test_duplicate_transaction_is_idempotent(client, app, auth):
    headers = auth()["headers"]
    catalog = products_by_name(client, headers)
    sale = create_sale(client, headers, [{"product_id": catalog["Torta"]["id"], "quantity": 1}])
    payment = create_payment(client, headers, sale["id"]).json()
    pey = app.state.pey_client
    db = app.state.db.session()
    try:
        record = db.get(Payment, payment["id"])
        tx = ProviderTransaction(
            id="TX-DUP",
            status="PAID",
            amount_cents=record.expected_amount_cents,
            currency="MXN",
            payment_method="CODI",
            date_paid=int(time.time()),
        )
        from app.services.payments import register_paid_transaction

        register_paid_transaction(db, record, tx, source="test")
        register_paid_transaction(db, record, tx, source="test")
        db.refresh(record)
        assert record.status == "paid"
        review_events = [e for e in record.events if e.event_type == "payment_review"]
        assert review_events == []
    finally:
        db.close()
    assert pey.mode == "mock"


def test_provider_error_on_qr_creation(client, app, auth):
    headers = auth()["headers"]
    catalog = products_by_name(client, headers)
    sale = create_sale(client, headers, [{"product_id": catalog["Agua"]["id"], "quantity": 1}])

    class FailingPey:
        mode = "mock"

        def create_qr(self, **kwargs):
            raise PeyError("Proveedor caído", status_code=503, error_type="DOWN")

        def list_transactions(self, qr_id):
            return []

    original = app.state.pey_client
    app.state.pey_client = FailingPey()
    try:
        response = client.post("/api/payments", headers=headers, json={"sale_id": sale["id"]})
        assert response.status_code == 503
        assert "No se pudo generar" in response.json()["detail"]
    finally:
        app.state.pey_client = original
    sale_after = client.get(f"/api/sales/{sale['id']}", headers=headers).json()
    assert sale_after["status"] == "failed"
    assert sale_after["payment"]["status"] == "failed"


def test_simulate_endpoint_disabled_without_mock(tmp_path):
    from fastapi.testclient import TestClient

    from app.main import create_app
    from conftest import make_settings

    application = create_app(
        make_settings(tmp_path, pey_mock=False, pey_api_key="fake-key", pey_webhook_secret="")
    )
    with TestClient(application) as test_client:
        reg = test_client.post(
            "/api/auth/register",
            json={
                "business_name": "Real",
                "business_type": "Cafetería",
                "name": "Ana",
                "email": "real@tikepay.mx",
                "password": "secreto123",
            },
        )
        headers = {"Authorization": f"Bearer {reg.json()['access_token']}"}
        response = test_client.post("/api/payments/1/simulate-paid", headers=headers, json={})
        assert response.status_code == 403
        health = test_client.get("/api/health").json()
        assert health["provider_mode"] == "pey"
        assert health["provider_ready"] is True
    application.state.db.drop_all()


def test_dashboard_metrics_and_filters(client, auth):
    headers = auth()["headers"]
    catalog = products_by_name(client, headers)
    empty = client.get("/api/dashboard/today", headers=headers).json()
    assert empty["confirmed_revenue_cents"] == 0
    assert empty["avg_ticket_cents"] == 0
    assert empty["top_products"] == []
    assert len(empty["sales_evolution"]) == 7

    sale1 = create_sale(
        client,
        headers,
        [{"product_id": catalog["Café"]["id"], "quantity": 2}],
    )
    sale2 = create_sale(
        client,
        headers,
        [
            {"product_id": catalog["Taco"]["id"], "quantity": 3},
            {"product_id": catalog["Café"]["id"], "quantity": 1},
        ],
    )
    p1 = create_payment(client, headers, sale1["id"]).json()
    client.post(f"/api/payments/{p1['id']}/simulate-paid", headers=headers, json={})
    p2 = create_payment(client, headers, sale2["id"]).json()
    # Leave p2 pending to verify it is not counted as revenue.

    dashboard = client.get("/api/dashboard/today", headers=headers).json()
    assert dashboard["confirmed_revenue_cents"] == 5000
    assert dashboard["sales_count"] == 1
    assert dashboard["avg_ticket_cents"] == 5000
    assert dashboard["codi_confirmed_count"] == 1
    assert dashboard["pending_payments_count"] == 1
    assert dashboard["top_products"][0]["name"] == "Café"
    assert dashboard["top_products"][0]["quantity"] == 2
    assert dashboard["top_products"][0]["revenue_cents"] == 5000

    summary = client.get("/api/dashboard/summary?days=30", headers=headers).json()
    assert len(summary["sales_evolution"]) == 30

    all_sales = client.get("/api/sales", headers=headers).json()
    assert len(all_sales) == 2
    paid_sales = client.get("/api/sales?status=paid", headers=headers).json()
    assert len(paid_sales) == 1
    assert paid_sales[0]["folio"] == sale1["folio"]
    searched = client.get(f"/api/sales?folio={sale2['folio']}", headers=headers).json()
    assert len(searched) == 1
    assert searched[0]["id"] == sale2["id"]
    assert p2["status"] == "pending"


def test_webhook_confirms_payment_with_valid_signature(client, app, auth):
    headers = auth()["headers"]
    catalog = products_by_name(client, headers)
    sale = create_sale(client, headers, [{"product_id": catalog["Hamburguesa"]["id"], "quantity": 1}])
    payment = create_payment(client, headers, sale["id"]).json()

    payload = {
        "amount": 65,
        "apiKeyId": "key_123",
        "codiQrId": payment["pey_qr_id"],
        "concept": "TikePay",
        "datePaid": int(time.time()),
        "metadata": {},
        "numRef": payment["reference"],
        "transactionId": "01WEBHOOKTX000000000000001",
        "type": "codi.qr.payment_received",
    }
    body, wh_headers = sign_webhook(payload, webhook_id="msg_1")
    ignored_body, ignored_headers = sign_webhook(payload, webhook_id="msg_mock_ignored")

    # In mock mode the payment was created in mock provider; webhook ignores provider mismatch.
    response = client.post("/api/webhooks/pey", content=ignored_body, headers=ignored_headers)
    assert response.status_code == 200
    assert response.json()["status"] == "ignored"

    # Create a real-mode payment record directly to test webhook processing.
    db = app.state.db.session()
    try:
        record = db.get(Payment, payment["id"])
        record.provider_mode = "pey"
        db.commit()
    finally:
        db.close()

    response = client.post("/api/webhooks/pey", content=body, headers=wh_headers)
    assert response.status_code == 200
    assert response.json()["status"] == "processed"
    assert response.json()["payment_status"] == "paid"

    duplicate = client.post("/api/webhooks/pey", content=body, headers=wh_headers)
    assert duplicate.status_code == 200
    assert duplicate.json()["status"] == "duplicate"

    sale_after = client.get(f"/api/sales/{sale['id']}", headers=headers).json()
    assert sale_after["status"] == "paid"
    assert sale_after["payment_method"] == "codi"


def test_webhook_rejects_invalid_signature_and_handles_wrong_amount(client, app, auth):
    headers = auth()["headers"]
    catalog = products_by_name(client, headers)
    sale = create_sale(client, headers, [{"product_id": catalog["Agua"]["id"], "quantity": 1}])
    payment = create_payment(client, headers, sale["id"]).json()
    db = app.state.db.session()
    try:
        record = db.get(Payment, payment["id"])
        record.provider_mode = "pey"
        db.commit()
    finally:
        db.close()

    payload = {
        "amount": 20,
        "codiQrId": payment["pey_qr_id"],
        "datePaid": int(time.time()),
        "transactionId": "TX_BAD_SIG",
        "type": "codi.qr.payment_received",
    }
    body, wh_headers = sign_webhook(payload, webhook_id="msg_bad")
    bad_headers = dict(wh_headers)
    bad_headers["webhook-signature"] = "v1,AAAA"
    assert client.post("/api/webhooks/pey", content=body, headers=bad_headers).status_code == 401

    expired_ts = int(time.time()) - 10000
    body2, old_headers = sign_webhook(payload, webhook_id="msg_old", timestamp=expired_ts)
    assert client.post("/api/webhooks/pey", content=body2, headers=old_headers).status_code == 401

    wrong_payload = dict(payload, amount=1, transactionId="TX_WRONG_AMOUNT")
    body3, headers3 = sign_webhook(wrong_payload, webhook_id="msg_wrong")
    response = client.post("/api/webhooks/pey", content=body3, headers=headers3)
    assert response.status_code == 200
    assert response.json()["payment_status"] == "review"


def test_webhook_requires_secret(tmp_path):
    from fastapi.testclient import TestClient

    from app.main import create_app
    from conftest import make_settings

    application = create_app(make_settings(tmp_path, pey_webhook_secret=""))
    with TestClient(application) as test_client:
        body, headers = sign_webhook({"type": "codi.qr.payment_received"})
        assert test_client.post("/api/webhooks/pey", content=body, headers=headers).status_code == 503
    application.state.db.drop_all()


def test_rate_limiting_on_auth(tmp_path):
    from fastapi.testclient import TestClient

    from app.main import create_app
    from conftest import make_settings

    application = create_app(make_settings(tmp_path, auth_rate_limit_per_minute=2))
    with TestClient(application) as test_client:
        bad = {"email": "nadie@tikepay.mx", "password": "mala"}
        assert test_client.post("/api/auth/login", json=bad).status_code == 401
        assert test_client.post("/api/auth/login", json=bad).status_code == 401
        third = test_client.post("/api/auth/login", json=bad)
        assert third.status_code == 429
    application.state.db.drop_all()
