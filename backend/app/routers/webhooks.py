from __future__ import annotations

import json
import logging
from datetime import datetime

from fastapi import APIRouter, Depends, HTTPException, Request
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.config import Settings
from app.core.deps import get_db
from app.core.security import verify_standard_webhook
from app.models.models import Payment, WebhookEvent
from app.services.payments import register_paid_transaction
from app.services.pey_client import ProviderTransaction, pesos_to_cents

logger = logging.getLogger("tikepay.webhooks")
router = APIRouter(prefix="/api/webhooks", tags=["webhooks"])


@router.post("/pey")
async def pey_webhook(request: Request, db: Session = Depends(get_db)) -> dict:
    settings: Settings = request.app.state.settings
    if not settings.pey_webhook_secret:
        raise HTTPException(
            status_code=503,
            detail="PEY_WEBHOOK_SECRET no está configurado en el backend",
        )

    raw_body = await request.body()
    webhook_id = request.headers.get("webhook-id")
    webhook_timestamp = request.headers.get("webhook-timestamp")
    webhook_signature = request.headers.get("webhook-signature")

    valid = verify_standard_webhook(
        secret=settings.pey_webhook_secret,
        webhook_id=webhook_id,
        webhook_timestamp=webhook_timestamp,
        webhook_signature=webhook_signature,
        payload=raw_body,
    )
    if not valid:
        raise HTTPException(status_code=401, detail="Firma de webhook inválida")

    try:
        payload = json.loads(raw_body)
    except json.JSONDecodeError as exc:
        raise HTTPException(status_code=400, detail="Payload JSON inválido") from exc
    if not isinstance(payload, dict):
        raise HTTPException(status_code=400, detail="Payload inválido")
    assert webhook_id is not None

    event = WebhookEvent(
        webhook_id=webhook_id,
        event_type=str(payload.get("type", ""))[:80],
        payload=payload,
    )
    db.add(event)
    try:
        db.flush()
    except IntegrityError:
        db.rollback()
        return {"status": "duplicate"}

    if payload.get("type") != "codi.qr.payment_received":
        db.commit()
        return {"status": "ignored", "reason": "unsupported_event"}

    qr_id = str(payload.get("codiQrId") or "")
    transaction_id = str(payload.get("transactionId") or "")
    if not qr_id or not transaction_id:
        db.commit()
        return {"status": "ignored", "reason": "missing_fields"}

    payment = db.scalar(select(Payment).where(Payment.pey_qr_id == qr_id))
    if payment is None:
        db.commit()
        logger.info("Webhook para QR desconocido: %s", qr_id)
        return {"status": "ignored", "reason": "unknown_qr"}
    if payment.provider_mode != "pey":
        db.commit()
        return {"status": "ignored", "reason": "provider_mode_mismatch"}

    try:
        amount_cents = pesos_to_cents(payload.get("amount", 0))
        date_paid = payload.get("datePaid")
        date_paid_int = int(date_paid) if date_paid is not None else None
    except Exception:
        db.commit()
        return {"status": "ignored", "reason": "invalid_amount"}

    tx = ProviderTransaction(
        id=transaction_id,
        status="PAID",
        amount_cents=amount_cents,
        currency="MXN",
        payment_method="CODI",
        date_created=date_paid_int,
        date_paid=date_paid_int,
        description=payload.get("concept"),
        raw=payload,
    )
    try:
        register_paid_transaction(db, payment, tx, source="webhook")
    except Exception:
        db.rollback()
        logger.exception("Error procesando webhook Pey")
        raise HTTPException(status_code=500, detail="Error procesando webhook")

    return {"status": "processed", "payment_status": payment.status}
