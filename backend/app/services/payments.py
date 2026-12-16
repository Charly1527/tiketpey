from __future__ import annotations

import secrets
from datetime import datetime, timedelta, timezone

from fastapi import HTTPException, status
from sqlalchemy import select, update
from sqlalchemy.orm import Session

from app.core.config import Settings
from app.models.models import Business, Payment, PaymentEvent, Sale, User, utcnow
from app.services.pey_client import PeyClient, PeyError, ProviderTransaction

ACTIVE_PAYMENT_STATUSES = {"pending"}
FINAL_FAILED_STATUSES = {"expired", "cancelled", "failed"}


def add_event(
    db: Session,
    payment: Payment,
    event_type: str,
    message: str = "",
    data: dict | None = None,
) -> None:
    db.add(
        PaymentEvent(
            payment_id=payment.id,
            event_type=event_type,
            message=message[:500],
            data=data or {},
        )
    )


def generate_num_ref() -> str:
    return str(secrets.randbelow(9_000_000) + 1_000_000)


def _new_payment(
    db: Session, settings: Settings, user: User, sale: Sale, idempotency_key: str | None
) -> Payment:
    payment = Payment(
        sale_id=sale.id,
        business_id=user.business_id,
        reference=generate_num_ref(),
        expected_amount_cents=sale.total_cents,
        currency="MXN",
        status="pending",
        provider_mode=settings.provider_mode,
        idempotency_key=idempotency_key,
        created_at=utcnow(),
        expires_at=utcnow() + timedelta(seconds=settings.pey_qr_expiration_seconds),
        seen_transaction_ids=[],
    )
    db.add(payment)
    db.flush()
    return payment


def create_payment(
    db: Session,
    settings: Settings,
    pey: PeyClient,
    user: User,
    sale_id: int,
    idempotency_key: str | None = None,
) -> tuple[Payment, bool]:
    sale = db.get(Sale, sale_id)
    if sale is None or sale.business_id != user.business_id:
        raise HTTPException(status_code=404, detail="Venta no encontrada")

    if idempotency_key:
        existing_idem = db.scalar(
            select(Payment).where(
                Payment.business_id == user.business_id,
                Payment.idempotency_key == idempotency_key,
            )
        )
        if existing_idem is not None:
            if existing_idem.sale_id != sale_id:
                raise HTTPException(
                    status_code=409,
                    detail="La llave de idempotencia ya se usó para otra venta",
                )
            return existing_idem, False

    if sale.status == "paid":
        raise HTTPException(status_code=409, detail="La venta ya está pagada")
    if sale.status in {"cancelled"}:
        raise HTTPException(status_code=409, detail="La venta está cancelada")
    if sale.total_cents <= 0:
        raise HTTPException(status_code=422, detail="El total de la venta debe ser mayor a cero")

    # Reuse an active pending payment instead of generating duplicate QRs.
    active = db.scalar(
        select(Payment)
        .where(
            Payment.sale_id == sale.id,
            Payment.business_id == user.business_id,
            Payment.status == "pending",
        )
        .order_by(Payment.id.desc())
    )
    if active is not None and active.expires_at > utcnow() and active.pey_qr_string:
        return active, False

    if active is not None and active.status == "pending":
        active.status = "expired"
        add_event(db, active, "payment_expired", "Cobro anterior expirado antes de regenerar")
        if sale.status == "pending":
            sale.status = "expired"
        db.flush()

    payment = _new_payment(db, settings, user, sale, idempotency_key)
    concept = f"TikePay {sale.folio}"[:40]
    try:
        qr = pey.create_qr(
            amount_cents=sale.total_cents,
            concept=concept,
            expiration_seconds=settings.pey_qr_expiration_seconds,
            num_ref=payment.reference,
            metadata={"folio": sale.folio, "payment_id": str(payment.id)},
        )
    except PeyError as exc:
        payment.status = "failed"
        payment.last_error = exc.message[:500]
        add_event(
            db,
            payment,
            "qr_creation_failed",
            exc.message,
            {"type": exc.error_type, "request_id": exc.request_id},
        )
        sale.status = "failed"
        db.commit()
        raise HTTPException(
            status_code=exc.status_code,
            detail=f"No se pudo generar el QR CoDi: {exc.message}",
        ) from exc
    except Exception as exc:  # pragma: no cover - defensive
        payment.status = "failed"
        payment.last_error = "Error inesperado al generar el QR"
        add_event(db, payment, "qr_creation_failed", "Error inesperado")
        sale.status = "failed"
        db.commit()
        raise HTTPException(status_code=502, detail="No se pudo generar el QR CoDi") from exc

    payment.pey_qr_id = qr.id
    payment.pey_qr_string = qr.qr_string
    sale.status = "pending"
    add_event(
        db,
        payment,
        "qr_created",
        "QR CoDi generado",
        {"pey_qr_id": qr.id, "provider_mode": settings.provider_mode},
    )
    db.commit()
    db.refresh(payment)
    return payment, True


def _mark_review(
    db: Session,
    payment: Payment,
    sale: Sale,
    reason: str,
    message: str,
    tx: ProviderTransaction,
) -> None:
    previous = payment.status
    payment.status = "review"
    sale.status = "review"
    add_event(
        db,
        payment,
        "payment_review",
        message,
        {
            "reason": reason,
            "previous_status": previous,
            "transaction_id": tx.id,
            "provider_amount_cents": tx.amount_cents,
            "expected_amount_cents": payment.expected_amount_cents,
            "currency": tx.currency,
        },
    )


def apply_transactions(
    db: Session, payment: Payment, transactions: list[ProviderTransaction], source: str
) -> Payment:
    """Apply provider transactions to a payment using explicit reconciliation rules.

    Financial rules:
    - Only PAID transactions with exact amount, MXN currency and CODI method confirm.
    - Reused transaction IDs are idempotent no-ops.
    - Additional distinct PAID transactions, late payments and mismatches move to review.
    """
    sale = db.get(Sale, payment.sale_id)
    if sale is None:
        raise HTTPException(status_code=500, detail="Venta asociada no encontrada")

    paid = [tx for tx in transactions if tx.status.upper() == "PAID"]
    paid.sort(key=lambda tx: (tx.date_paid or 0, tx.id))
    seen: list = list(payment.seen_transaction_ids or [])

    for tx in paid:
        if not tx.id:
            continue
        if tx.id in seen:
            continue
        seen.append(tx.id)
        payment.seen_transaction_ids = seen

        amount_ok = tx.amount_cents == payment.expected_amount_cents
        currency_ok = tx.currency.upper() == "MXN"
        method_ok = tx.payment_method in (None, "CODI")

        if not amount_ok or not currency_ok or not method_ok:
            reasons = []
            if not amount_ok:
                reasons.append("amount_mismatch")
            if not currency_ok:
                reasons.append("currency_mismatch")
            if not method_ok:
                reasons.append("method_mismatch")
            _mark_review(
                db,
                payment,
                sale,
                "+".join(reasons),
                "La transacción no coincide con el cobro esperado: " + ", ".join(reasons),
                tx,
            )
            continue

        if payment.status == "paid" or payment.provider_transaction_id:
            _mark_review(
                db,
                payment,
                sale,
                "multiple_payments",
                "Se detectó un segundo pago distinto para el mismo QR",
                tx,
            )
            continue

        if payment.status in FINAL_FAILED_STATUSES or payment.status == "review":
            _mark_review(
                db,
                payment,
                sale,
                "late_payment",
                "Se recibió un pago después de expirar o cancelar el cobro",
                tx,
            )
            continue

        if payment.status != "pending":
            continue

        paid_at = (
            datetime.fromtimestamp(tx.date_paid, tz=timezone.utc).replace(tzinfo=None)
            if tx.date_paid
            else utcnow()
        )
        payment.status = "paid"
        payment.provider_transaction_id = tx.id
        payment.confirmed_at = paid_at
        payment.last_error = None
        sale.status = "paid"
        sale.payment_method = "codi"
        sale.confirmed_at = paid_at
        add_event(
            db,
            payment,
            "payment_confirmed",
            "Pago confirmado con evidencia válida del proveedor",
            {
                "transaction_id": tx.id,
                "amount_cents": tx.amount_cents,
                "currency": tx.currency,
                "date_paid": tx.date_paid,
                "source": source,
            },
        )
    return payment


def mark_expired_if_needed(db: Session, payment: Payment) -> None:
    if payment.status != "pending":
        return
    if payment.expires_at <= utcnow():
        payment.status = "expired"
        sale = db.get(Sale, payment.sale_id)
        if sale is not None and sale.status in {"pending", "draft"}:
            sale.status = "expired"
        add_event(db, payment, "payment_expired", "El QR CoDi expiró sin pago confirmado")


def reconcile_payment(
    db: Session,
    pey: PeyClient,
    payment: Payment,
    *,
    source: str = "poll",
    force: bool = False,
) -> Payment:
    """Query provider transactions and reconcile state. Safe to call repeatedly."""
    if payment.status in {"paid"} and not force:
        return payment
    if not payment.pey_qr_id:
        mark_expired_if_needed(db, payment)
        db.commit()
        return payment

    if pey.mode != payment.provider_mode:
        payment.last_error = (
            f"El cobro se creó en modo {payment.provider_mode} y el servidor está en modo {pey.mode}"
        )
        db.commit()
        return payment

    now = utcnow()
    # Avoid hammering Pey if the same payment is polled more than once per second.
    if (
        not force
        and payment.last_checked_at is not None
        and (now - payment.last_checked_at).total_seconds() < 1.0
    ):
        return payment

    payment.last_checked_at = now
    try:
        transactions = pey.list_transactions(payment.pey_qr_id)
        payment.last_error = None
    except PeyError as exc:
        payment.last_error = exc.message[:500]
        add_event(db, payment, "reconcile_error", exc.message, {"type": exc.error_type})
        if payment.status == "pending" and payment.expires_at <= now:
            mark_expired_if_needed(db, payment)
        db.commit()
        return payment

    apply_transactions(db, payment, transactions, source)
    if payment.status == "pending" and payment.expires_at <= now:
        mark_expired_if_needed(db, payment)
    db.commit()
    return payment


def cancel_payment(db: Session, payment: Payment) -> Payment:
    if payment.status == "paid":
        raise HTTPException(status_code=409, detail="No se puede cancelar un cobro ya pagado")
    if payment.status == "review":
        raise HTTPException(status_code=409, detail="El cobro está en revisión")
    if payment.status == "pending":
        payment.status = "cancelled"
        sale = db.get(Sale, payment.sale_id)
        if sale is not None and sale.status in {"pending", "draft"}:
            sale.status = "cancelled"
        add_event(
            db,
            payment,
            "payment_cancelled",
            "Cobro cancelado localmente; el QR podría seguir siendo pagadero hasta expirar",
        )
        db.commit()
    return payment


def register_paid_transaction(
    db: Session, payment: Payment, tx: ProviderTransaction, source: str
) -> Payment:
    apply_transactions(db, payment, [tx], source)
    db.commit()
    return payment


def build_receipt_text(
    business: Business, sale: Sale, payment: Payment | None
) -> str:
    from zoneinfo import ZoneInfo

    tz = ZoneInfo("America/Mexico_City")
    when = (sale.confirmed_at or sale.created_at).replace(tzinfo=timezone.utc).astimezone(tz)
    lines = [
        "TIKEPAY",
        "Comprobante de venta",
        f"Negocio: {business.name}",
        f"Folio: {sale.folio}",
        f"Fecha: {when.strftime('%d/%m/%Y %H:%M')}",
        "--------------------------------",
    ]
    for item in sale.items:
        lines.append(
            f"{item.quantity} x {item.concept}  ${item.unit_price_cents / 100:.2f}  "
            f"${item.subtotal_cents / 100:.2f}"
        )
    lines.append("--------------------------------")
    lines.append(f"Total: ${sale.total_cents / 100:.2f} MXN")
    lines.append(f"Metodo: {'CoDi' if sale.payment_method == 'codi' else (sale.payment_method or 'Pendiente')}")
    lines.append(f"Estado: {'Pagado' if sale.status == 'paid' else sale.status}")
    if payment is not None:
        lines.append(f"Referencia: {payment.reference}")
        if payment.provider_transaction_id:
            lines.append(f"Transaccion: {payment.provider_transaction_id}")
    lines.append("")
    lines.append("Comprobante interno TikePay. No es una factura fiscal (CFDI).")
    return "\n".join(lines)
