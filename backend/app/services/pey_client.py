from __future__ import annotations

import json
import secrets
import threading
from dataclasses import dataclass, field
from datetime import datetime, timezone
from decimal import Decimal, ROUND_HALF_UP
from typing import Any, Protocol

import httpx


def pesos_to_cents(value: Any) -> int:
    """Convert a MXN amount (pesos, as sent by Pey) to integer cents."""
    amount = Decimal(str(value))
    return int((amount * 100).quantize(Decimal("1"), rounding=ROUND_HALF_UP))


def cents_to_pesos(cents: int) -> float:
    return round(cents / 100, 2)


class PeyError(Exception):
    def __init__(
        self,
        message: str,
        *,
        status_code: int = 502,
        error_type: str = "PEY_ERROR",
        request_id: str | None = None,
        provider_status: int | None = None,
    ) -> None:
        super().__init__(message)
        self.message = message
        self.status_code = status_code
        self.error_type = error_type
        self.request_id = request_id
        self.provider_status = provider_status


@dataclass
class ProviderQr:
    id: str
    qr_string: str
    raw: dict = field(default_factory=dict)


@dataclass
class ProviderTransaction:
    id: str
    status: str
    amount_cents: int
    currency: str
    payment_method: str | None = None
    date_created: int | None = None
    date_paid: int | None = None
    description: str | None = None
    raw: dict = field(default_factory=dict)


class PeyClient(Protocol):
    mode: str

    def create_qr(
        self,
        *,
        amount_cents: int,
        concept: str,
        expiration_seconds: int,
        num_ref: str,
        metadata: dict | None = None,
    ) -> ProviderQr: ...

    def list_transactions(self, qr_id: str) -> list[ProviderTransaction]: ...


class HttpPeyClient:
    """Official Pey CoDi API client (https://docs.pey.mx/openapi.json)."""

    mode = "pey"

    def __init__(
        self,
        *,
        api_key: str,
        base_url: str = "https://api.pey.mx",
        timeout: float = 15.0,
        transport: httpx.BaseTransport | None = None,
    ) -> None:
        self.api_key = api_key
        self.base_url = base_url.rstrip("/")
        self.timeout = timeout
        self._transport = transport

    def _client(self) -> httpx.Client:
        headers = {
            "Authorization": f"Bearer {self.api_key}",
            "Accept": "application/json",
            "Content-Type": "application/json",
        }
        kwargs: dict = {"timeout": self.timeout, "headers": headers}
        if self._transport is not None:
            kwargs["transport"] = self._transport
        return httpx.Client(**kwargs)

    def _raise_for_error(self, response: httpx.Response) -> None:
        message = f"Pey respondió HTTP {response.status_code}"
        error_type = "PEY_ERROR"
        request_id = None
        try:
            body = response.json()
            error = body.get("error", {}) if isinstance(body, dict) else {}
            if isinstance(error, dict):
                message = str(error.get("message") or message)
                error_type = str(error.get("type") or error_type)
                request_id = error.get("requestId")
        except Exception:
            pass
        if response.status_code == 429:
            message = "Límite de llamadas de Pey alcanzado. Intenta más tarde."
        status_code = 503 if response.status_code in {429, 500, 502, 503, 504} else 502
        raise PeyError(
            message,
            status_code=status_code,
            error_type=error_type,
            request_id=request_id,
            provider_status=response.status_code,
        )

    def create_qr(
        self,
        *,
        amount_cents: int,
        concept: str,
        expiration_seconds: int,
        num_ref: str,
        metadata: dict | None = None,
    ) -> ProviderQr:
        if not self.api_key:
            raise PeyError(
                "PEY_API_KEY no está configurada en el backend",
                status_code=503,
                error_type="NOT_CONFIGURED",
            )
        payload: dict[str, Any] = {
            "amount": cents_to_pesos(amount_cents),
            "concept": concept[:40],
            "expiration": expiration_seconds,
            "numRef": num_ref,
            "generateImage": False,
        }
        if metadata:
            payload["metadata"] = metadata
        try:
            with self._client() as client:
                response = client.post(f"{self.base_url}/codi/qr", json=payload)
        except httpx.HTTPError as exc:
            raise PeyError(
                "No se pudo conectar con Pey", status_code=503, error_type="NETWORK_ERROR"
            ) from exc
        if response.status_code != 201:
            self._raise_for_error(response)
        try:
            body = response.json()
            return ProviderQr(
                id=str(body["id"]),
                qr_string=str(body["qrString"]),
                raw={"id": body.get("id")},
            )
        except Exception as exc:
            raise PeyError(
                "Respuesta inesperada de Pey al crear el QR",
                status_code=502,
                error_type="INVALID_RESPONSE",
            ) from exc

    @staticmethod
    def _parse_transaction(item: dict) -> ProviderTransaction:
        date_paid = item.get("datePaid")
        return ProviderTransaction(
            id=str(item.get("id", "")),
            status=str(item.get("status", "")).upper(),
            amount_cents=pesos_to_cents(item.get("amount", 0)),
            currency=str(item.get("currency", "")).upper(),
            payment_method=(str(item["paymentMethod"]).upper() if item.get("paymentMethod") else None),
            date_created=item.get("dateCreated"),
            date_paid=date_paid,
            description=item.get("description"),
            raw=item,
        )

    def list_transactions(self, qr_id: str) -> list[ProviderTransaction]:
        if not self.api_key:
            raise PeyError(
                "PEY_API_KEY no está configurada en el backend",
                status_code=503,
                error_type="NOT_CONFIGURED",
            )
        transactions: list[ProviderTransaction] = []
        next_token: str | None = None
        seen_tokens: set[str] = set()
        try:
            with self._client() as client:
                for _ in range(20):
                    params = {"nextToken": next_token} if next_token else None
                    response = client.get(
                        f"{self.base_url}/transaction/codi/qr/{qr_id}", params=params
                    )
                    if response.status_code != 200:
                        self._raise_for_error(response)
                    body = response.json()
                    for item in body.get("items", []) or []:
                        transactions.append(self._parse_transaction(item))
                    token = body.get("nextToken")
                    if not token or token in seen_tokens:
                        break
                    seen_tokens.add(token)
                    next_token = token
        except PeyError:
            raise
        except httpx.HTTPError as exc:
            raise PeyError(
                "No se pudo conectar con Pey", status_code=503, error_type="NETWORK_ERROR"
            ) from exc
        except Exception as exc:
            raise PeyError(
                "Respuesta inesperada de Pey al consultar transacciones",
                status_code=502,
                error_type="INVALID_RESPONSE",
            ) from exc
        return transactions


class MockPeyClient:
    """Isolated in-memory provider used ONLY for tests and explicit demo mode.

    It is never selected in production (Settings.validate_runtime rejects it).
    """

    mode = "mock"

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._qrs: dict[str, dict] = {}
        self._counter = 0

    def create_qr(
        self,
        *,
        amount_cents: int,
        concept: str,
        expiration_seconds: int,
        num_ref: str,
        metadata: dict | None = None,
    ) -> ProviderQr:
        with self._lock:
            self._counter += 1
            qr_id = f"MOCK{secrets.token_hex(16)}"
            qr_string = json.dumps(
                {
                    "TYP": 1,
                    "v": "01",
                    "ic": 0,
                    "IDC": qr_id,
                    "mock": True,
                    "amount": cents_to_pesos(amount_cents),
                    "ref": num_ref,
                },
                separators=(",", ":"),
            )
            self._qrs[qr_id] = {
                "id": qr_id,
                "amount_cents": amount_cents,
                "concept": concept,
                "num_ref": num_ref,
                "expiration": expiration_seconds,
                "transactions": [],
            }
            return ProviderQr(id=qr_id, qr_string=qr_string, raw={"id": qr_id, "mock": True})

    def list_transactions(self, qr_id: str) -> list[ProviderTransaction]:
        with self._lock:
            qr = self._qrs.get(qr_id)
            if qr is None:
                raise PeyError(
                    "QR no encontrado",
                    status_code=502,
                    error_type="NOT_FOUND",
                    provider_status=404,
                )
            return [
                ProviderTransaction(
                    id=tx.id,
                    status=tx.status,
                    amount_cents=tx.amount_cents,
                    currency=tx.currency,
                    payment_method=tx.payment_method,
                    date_created=tx.date_created,
                    date_paid=tx.date_paid,
                    description=tx.description,
                    raw=dict(tx.raw),
                )
                for tx in qr["transactions"]
            ]

    # Demo/test helpers -------------------------------------------------
    def simulate_payment(
        self,
        qr_id: str,
        *,
        amount_cents: int | None = None,
        currency: str = "MXN",
        status: str = "PAID",
        transaction_id: str | None = None,
    ) -> ProviderTransaction:
        with self._lock:
            qr = self._qrs.get(qr_id)
            if qr is None:
                raise PeyError("QR no encontrado", status_code=404, error_type="NOT_FOUND")
            self._counter += 1
            tx_id = transaction_id or f"MOCKTX{secrets.token_hex(16)}"
            now = int(datetime.now(timezone.utc).timestamp())
            tx = ProviderTransaction(
                id=tx_id,
                status=status.upper(),
                amount_cents=amount_cents if amount_cents is not None else qr["amount_cents"],
                currency=currency.upper(),
                payment_method="CODI",
                date_created=now,
                date_paid=now if status.upper() == "PAID" else None,
                description=qr["concept"],
                raw={"mock": True},
            )
            qr["transactions"].append(tx)
            return tx
