from __future__ import annotations

from fastapi import APIRouter, Depends, Header, HTTPException, Request, Response, status
from sqlalchemy import select
from sqlalchemy.orm import Session, selectinload

from app.core.config import Settings
from app.core.deps import get_current_user, get_db, get_pey_client, get_settings
from app.models.models import Payment, Sale, User
from app.schemas.schemas import PaymentCreate, PaymentOut, SimulatePaymentRequest
from app.services.payments import cancel_payment, create_payment, reconcile_payment
from app.services.pey_client import MockPeyClient, PeyError

router = APIRouter(prefix="/api/payments", tags=["payments"])


def _owned_payment(db: Session, payment_id: int, user: User) -> Payment:
    payment = db.scalar(
        select(Payment)
        .where(Payment.id == payment_id)
        .options(selectinload(Payment.events))
    )
    if payment is None or payment.business_id != user.business_id:
        raise HTTPException(status_code=404, detail="Cobro no encontrado")
    return payment


@router.post("", response_model=PaymentOut)
def create_payment_endpoint(
    payload: PaymentCreate,
    response: Response,
    idempotency_key: str | None = Header(default=None, alias="Idempotency-Key", max_length=120),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
    pey=Depends(get_pey_client),
) -> Payment:
    payment, created = create_payment(
        db, settings, pey, user, payload.sale_id, idempotency_key
    )
    response.status_code = status.HTTP_201_CREATED if created else status.HTTP_200_OK
    return payment


@router.get("/{payment_id}", response_model=PaymentOut)
def get_payment(
    payment_id: int,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    pey=Depends(get_pey_client),
) -> Payment:
    payment = _owned_payment(db, payment_id, user)
    if payment.status == "pending":
        payment = reconcile_payment(db, pey, payment, source="poll")
    elif payment.status == "paid":
        # Keep response read-only; extra payments are detected by webhook reconciliation.
        pass
    return payment


@router.post("/{payment_id}/cancel", response_model=PaymentOut)
def cancel_payment_endpoint(
    payment_id: int,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Payment:
    payment = _owned_payment(db, payment_id, user)
    return cancel_payment(db, payment)


@router.post("/{payment_id}/simulate-paid", response_model=PaymentOut)
def simulate_paid(
    payment_id: int,
    payload: SimulatePaymentRequest,
    request: Request,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
    pey=Depends(get_pey_client),
) -> Payment:
    """Demo/test helper: only available when the backend runs with PEY_MOCK=true."""
    if not settings.pey_mock or not isinstance(pey, MockPeyClient):
        raise HTTPException(
            status_code=403,
            detail="La simulación de pagos solo está disponible en modo demostración (PEY_MOCK=true)",
        )
    payment = _owned_payment(db, payment_id, user)
    if not payment.pey_qr_id:
        raise HTTPException(status_code=409, detail="El cobro no tiene un QR asociado")
    try:
        pey.simulate_payment(
            payment.pey_qr_id,
            amount_cents=payload.amount_cents,
            currency=payload.currency,
            status=payload.status,
        )
    except PeyError as exc:
        raise HTTPException(status_code=404, detail=exc.message) from exc
    payment = reconcile_payment(db, pey, payment, source="simulate", force=True)
    return payment
