from __future__ import annotations

from datetime import datetime, timedelta, timezone

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session, selectinload

from app.core.deps import get_business, get_current_user, get_db
from app.models.models import Business, Payment, Product, Sale, SaleItem, User
from app.schemas.schemas import (
    ReceiptOut,
    SaleCreate,
    SaleItemOut,
    SaleOut,
    PaymentOut,
    to_epoch,
)
from app.services.payments import build_receipt_text

router = APIRouter(prefix="/api/sales", tags=["sales"])


def seed_catalog(db: Session, business_id: int) -> None:
    catalog = [
        ("Café", "Bebidas", 2500),
        ("Concha", "Panadería", 1500),
        ("Agua", "Bebidas", 2000),
        ("Taco", "Comida", 1800),
        ("Torta", "Comida", 4500),
        ("Refresco", "Bebidas", 2500),
        ("Flauta", "Comida", 2000),
        ("Quesadilla", "Comida", 3000),
        ("Hamburguesa", "Comida", 6500),
    ]
    for name, category, price_cents in catalog:
        db.add(
            Product(
                business_id=business_id,
                name=name,
                category=category,
                price_cents=price_cents,
            )
        )


def _serialize_sale(sale: Sale) -> SaleOut:
    latest_payment = None
    if sale.payments:
        latest_payment = max(sale.payments, key=lambda p: p.id)
    return SaleOut(
        id=sale.id,
        folio=sale.folio,
        business_id=sale.business_id,
        user_id=sale.user_id,
        created_at=sale.created_at,
        total_cents=sale.total_cents,
        status=sale.status,
        payment_method=sale.payment_method,
        confirmed_at=sale.confirmed_at,
        items=[SaleItemOut.model_validate(item) for item in sale.items],
        payment=PaymentOut.model_validate(latest_payment) if latest_payment else None,
    )


def _load_sale(db: Session, sale_id: int) -> Sale | None:
    return db.scalar(
        select(Sale)
        .where(Sale.id == sale_id)
        .options(
            selectinload(Sale.items),
            selectinload(Sale.payments).selectinload(Payment.events),
        )
    )


def _next_folio(db: Session, business_id: int) -> str:
    from zoneinfo import ZoneInfo

    now_mx = datetime.now(timezone.utc).astimezone(ZoneInfo("America/Mexico_City"))
    prefix = f"T{now_mx.strftime('%Y%m%d')}-{business_id:03d}-"
    count = db.scalar(
        select(func.count(Sale.id)).where(
            Sale.business_id == business_id, Sale.folio.like(f"{prefix}%")
        )
    )
    seq = int(count or 0) + 1
    for _ in range(50):
        candidate = f"{prefix}{seq:04d}"
        exists = db.scalar(select(Sale.id).where(Sale.folio == candidate))
        if not exists:
            return candidate
        seq += 1
    raise HTTPException(status_code=500, detail="No se pudo generar el folio")


@router.post("", response_model=SaleOut, status_code=status.HTTP_201_CREATED)
def create_sale(
    payload: SaleCreate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> SaleOut:
    product_ids = [item.product_id for item in payload.items if item.product_id is not None]
    products: dict[int, Product] = {}
    if product_ids:
        rows = db.scalars(
            select(Product).where(
                Product.business_id == user.business_id, Product.id.in_(set(product_ids))
            )
        ).all()
        products = {product.id: product for product in rows}

    sale = Sale(
        folio=_next_folio(db, user.business_id),
        business_id=user.business_id,
        user_id=user.id,
        status="draft",
        total_cents=0,
        payment_method=None,
    )
    db.add(sale)
    db.flush()

    total = 0
    for item in payload.items:
        if item.product_id is not None:
            product = products.get(item.product_id)
            if product is None:
                raise HTTPException(
                    status_code=404,
                    detail=f"Producto {item.product_id} no encontrado",
                )
            if not product.active:
                raise HTTPException(
                    status_code=422,
                    detail=f"El producto '{product.name}' está inactivo",
                )
            concept = product.name
            unit_price = product.price_cents
            product_id = product.id
        else:
            concept = (item.concept or "").strip()
            if not concept:
                raise HTTPException(status_code=422, detail="Concepto libre vacío")
            unit_price = int(item.unit_price_cents or 0)
            product_id = None
            if unit_price <= 0:
                raise HTTPException(
                    status_code=422, detail="El precio del concepto libre debe ser mayor a cero"
                )
        subtotal = item.quantity * unit_price
        total += subtotal
        sale.items.append(
            SaleItem(
                product_id=product_id,
                concept=concept[:120],
                quantity=item.quantity,
                unit_price_cents=unit_price,
                subtotal_cents=subtotal,
            )
        )

    if total <= 0:
        raise HTTPException(status_code=422, detail="El total de la venta debe ser mayor a cero")
    sale.total_cents = total
    db.commit()
    db.refresh(sale)
    loaded = _load_sale(db, sale.id)
    assert loaded is not None
    return _serialize_sale(loaded)


@router.get("", response_model=list[SaleOut])
def list_sales(
    status_filter: str | None = Query(default=None, alias="status"),
    date_from: str | None = Query(default=None, description="YYYY-MM-DD (hora México)"),
    date_to: str | None = Query(default=None, description="YYYY-MM-DD (hora México)"),
    folio: str | None = Query(default=None, max_length=40),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[SaleOut]:
    from zoneinfo import ZoneInfo

    query = (
        select(Sale)
        .where(Sale.business_id == user.business_id)
        .options(selectinload(Sale.items), selectinload(Sale.payments))
        .order_by(Sale.created_at.desc(), Sale.id.desc())
    )
    if status_filter:
        query = query.where(Sale.status == status_filter)
    if folio:
        query = query.where(Sale.folio.ilike(f"%{folio.strip()}%"))
    tz = ZoneInfo("America/Mexico_City")

    def parse_day(value: str, end: bool) -> datetime:
        try:
            day = datetime.strptime(value, "%Y-%m-%d")
        except ValueError:
            raise HTTPException(status_code=422, detail="Fecha inválida, use YYYY-MM-DD")
        local = day.replace(tzinfo=tz) + (timedelta(days=1) if end else timedelta(0))
        return local.astimezone(timezone.utc).replace(tzinfo=None)

    if date_from:
        query = query.where(Sale.created_at >= parse_day(date_from, end=False))
    if date_to:
        query = query.where(Sale.created_at < parse_day(date_to, end=True))
    sales = db.scalars(query.offset(offset).limit(limit)).all()
    return [_serialize_sale(sale) for sale in sales]


@router.get("/{sale_id}", response_model=SaleOut)
def get_sale(
    sale_id: int,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> SaleOut:
    sale = _load_sale(db, sale_id)
    if sale is None or sale.business_id != user.business_id:
        raise HTTPException(status_code=404, detail="Venta no encontrada")
    return _serialize_sale(sale)


@router.get("/{sale_id}/receipt", response_model=ReceiptOut)
def get_receipt(
    sale_id: int,
    business: Business = Depends(get_business),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ReceiptOut:
    sale = _load_sale(db, sale_id)
    if sale is None or sale.business_id != user.business_id:
        raise HTTPException(status_code=404, detail="Venta no encontrada")
    payment = max(sale.payments, key=lambda p: p.id) if sale.payments else None
    receipt_text = build_receipt_text(business, sale, payment)
    return ReceiptOut(
        business_name=business.name,
        business_type=business.business_type,
        folio=sale.folio,
        date=to_epoch(sale.confirmed_at or sale.created_at) or 0,
        items=[SaleItemOut.model_validate(item) for item in sale.items],
        total_cents=sale.total_cents,
        payment_method=sale.payment_method,
        status=sale.status,
        confirmed=sale.status == "paid",
        reference=payment.reference if payment else None,
        disclaimer="Comprobante interno TikePay. No es una factura fiscal (CFDI).",
        receipt_text=receipt_text,
    )
