"""Prueba de integración REAL con Pey (opt-in, deshabilitada por defecto).

- No se ejecuta en CI ni en `pytest` normal.
- Solo crea un QR CoDi de $0.01 MXN (1 centavo) y consulta sus transacciones.
- NO realiza transferencias ni pagos; no requiere cuenta bancaria.
- La API Key se lee de PEY_API_KEY y nunca se imprime ni se guarda.

Uso:
    cd backend
    PEY_REAL_TEST=1 PEY_API_KEY='...' .venv/bin/python -m pytest \
        tests/test_pey_real_integration.py -s

Requisitos:
    - API Key de Pey con CoDi habilitado (si Pey responde
      INVALID_STATE "API key does not have CoDi enabled", la prueba falla
      con ese mensaje y no se genera ningún QR).
    - Autorización del dueño de la cuenta para generar QRs de prueba.
"""

from __future__ import annotations

import os
import secrets

import pytest

from app.services.pey_client import HttpPeyClient, PeyError

pytestmark = pytest.mark.skipif(
    os.getenv("PEY_REAL_TEST") != "1" or not os.getenv("PEY_API_KEY"),
    reason=(
        "Prueba real deshabilitada. Usa PEY_REAL_TEST=1 PEY_API_KEY=... "
        "pytest tests/test_pey_real_integration.py -s"
    ),
)


def test_real_pey_create_qr_001_and_query_transactions():
    api_key = os.environ["PEY_API_KEY"]
    client = HttpPeyClient(
        api_key=api_key,
        base_url=os.getenv("PEY_BASE_URL", "https://api.pey.mx"),
        timeout=20.0,
    )
    num_ref = str(secrets.randbelow(9_000_000) + 1_000_000)

    try:
        qr = client.create_qr(
            amount_cents=1,  # $0.01 MXN
            concept="TikePay prueba 0.01",
            expiration_seconds=600,
            num_ref=num_ref,
            metadata={"source": "tikepay_real_integration_test"},
        )
    except PeyError as exc:
        assert api_key not in (exc.message or "")
        pytest.fail(
            "Pey rechazó la creación del QR real: "
            f"HTTP {exc.provider_status} {exc.error_type}: {exc.message}"
        )

    assert qr.id
    assert qr.qr_string
    assert api_key not in qr.qr_string

    transactions = client.list_transactions(qr.id)
    assert isinstance(transactions, list)
    # Un QR recién creado normalmente no tiene transacciones; no se asume
    # que la lista esté vacía por si la cuenta tiene actividad concurrente.
    for tx in transactions:
        assert tx.amount_cents >= 0
        assert tx.currency in {"MXN", ""}
