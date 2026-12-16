from __future__ import annotations

import json

import httpx
import pytest

from app.services.pey_client import (
    HttpPeyClient,
    PeyError,
    cents_to_pesos,
    pesos_to_cents,
)


def test_money_conversion_rounding():
    assert pesos_to_cents(150) == 15000
    assert pesos_to_cents(102.5) == 10250
    assert pesos_to_cents(0.01) == 1
    assert pesos_to_cents("19.99") == 1999
    assert cents_to_pesos(2500) == 25.0
    assert cents_to_pesos(1) == 0.01


def make_client(handler):
    return HttpPeyClient(
        api_key="secret-key",
        base_url="https://api.pey.mx",
        transport=httpx.MockTransport(handler),
    )


def test_create_qr_request_shape_and_response():
    captured = {}

    def handler(request: httpx.Request) -> httpx.Response:
        captured["method"] = request.method
        captured["url"] = str(request.url)
        captured["auth"] = request.headers.get("authorization")
        captured["body"] = json.loads(request.content)
        return httpx.Response(
            201,
            json={"id": "AB12CD34EF", "qrString": '{"TYP":1,"IDC":"AB12CD34EF"}', "qrImage": None},
        )

    client = make_client(handler)
    qr = client.create_qr(
        amount_cents=11500,
        concept="TikePay T20261215-001-0001",
        expiration_seconds=600,
        num_ref="1234567",
        metadata={"folio": "T20261215-001-0001"},
    )
    assert captured["method"] == "POST"
    assert captured["url"] == "https://api.pey.mx/codi/qr"
    assert captured["auth"] == "Bearer secret-key"
    assert captured["body"] == {
        "amount": 115.0,
        "concept": "TikePay T20261215-001-0001",
        "expiration": 600,
        "numRef": "1234567",
        "generateImage": False,
        "metadata": {"folio": "T20261215-001-0001"},
    }
    assert qr.id == "AB12CD34EF"
    assert qr.qr_string.startswith('{"TYP"')


def test_create_qr_truncates_concept_and_maps_errors():
    captured = {}

    def handler(request: httpx.Request) -> httpx.Response:
        captured["body"] = json.loads(request.content)
        return httpx.Response(
            429,
            json={
                "error": {
                    "message": "API call limit reached for the current period",
                    "type": "CALL_LIMIT_REACHED",
                    "requestId": "req-1",
                }
            },
        )

    client = make_client(handler)
    with pytest.raises(PeyError) as exc_info:
        client.create_qr(
            amount_cents=100,
            concept="x" * 100,
            expiration_seconds=600,
            num_ref="1",
        )
    assert len(captured["body"]["concept"]) == 40
    error = exc_info.value
    assert error.status_code == 503
    assert error.error_type == "CALL_LIMIT_REACHED"
    assert error.request_id == "req-1"
    assert "secret-key" not in error.message


def test_create_qr_without_api_key_is_not_sent():
    called = False

    def handler(request: httpx.Request) -> httpx.Response:  # pragma: no cover
        nonlocal called
        called = True
        return httpx.Response(500)

    client = HttpPeyClient(api_key="", transport=httpx.MockTransport(handler))
    with pytest.raises(PeyError) as exc_info:
        client.create_qr(
            amount_cents=100, concept="Test", expiration_seconds=600, num_ref="1"
        )
    assert exc_info.value.status_code == 503
    assert called is False


def test_list_transactions_paginates_and_parses_fields():
    pages = []

    def handler(request: httpx.Request) -> httpx.Response:
        pages.append((str(request.url), request.headers.get("authorization")))
        if request.url.params.get("nextToken") is None:
            return httpx.Response(
                200,
                json={
                    "items": [
                        {
                            "id": "TX1",
                            "status": "PAID",
                            "amount": 115,
                            "currency": "MXN",
                            "paymentMethod": "CODI",
                            "dateCreated": 1704067200,
                            "datePaid": 1704067260,
                            "description": "TikePay",
                        },
                        {
                            "id": "TX_PENDING",
                            "status": "PENDING",
                            "amount": 10.5,
                            "currency": "MXN",
                            "paymentMethod": "CODI",
                        },
                    ],
                    "nextToken": "page-2",
                },
            )
        assert request.url.params.get("nextToken") == "page-2"
        return httpx.Response(
            200,
            json={
                "items": [
                    {
                        "id": "TX2",
                        "status": "PAID",
                        "amount": 0.01,
                        "currency": "MXN",
                        "paymentMethod": "CODI",
                        "datePaid": 1704067300,
                    }
                ],
                "nextToken": None,
            },
        )

    client = make_client(handler)
    transactions = client.list_transactions("QRID")
    assert len(pages) == 2
    assert "transaction/codi/qr/QRID" in pages[0][0]
    assert pages[0][1] == "Bearer secret-key"
    assert [tx.id for tx in transactions] == ["TX1", "TX_PENDING", "TX2"]
    assert transactions[0].amount_cents == 11500
    assert transactions[0].status == "PAID"
    assert transactions[0].date_paid == 1704067260
    assert transactions[1].amount_cents == 1050
    assert transactions[2].amount_cents == 1


def test_list_transactions_maps_not_found_and_network_error():
    def not_found(request: httpx.Request) -> httpx.Response:
        return httpx.Response(
            404,
            json={"error": {"message": "Transaction not found", "type": "NOT_FOUND"}},
        )

    with pytest.raises(PeyError) as exc_info:
        make_client(not_found).list_transactions("missing")
    assert exc_info.value.provider_status == 404

    def network_error(request: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("boom")

    with pytest.raises(PeyError) as exc_info:
        make_client(network_error).list_transactions("qr")
    assert exc_info.value.error_type == "NETWORK_ERROR"
    assert exc_info.value.status_code == 503
