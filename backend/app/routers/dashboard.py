from __future__ import annotations

from datetime import date, datetime, timedelta, timezone
from zoneinfo import ZoneInfo

from fastapi import APIRouter, Depends, Query
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.deps import get_current_user, get_db
from app.models.models import Payment, Sale, SaleItem, User
from app.schemas.schemas import DashboardOut, EvolutionPoint, TopProduct

router = APIRouter(prefix="/api/dashboard", tags=["dashboard"])
MEXICO_TZ = ZoneInfo("America/Mexico_City")


def _day_bounds_utc(day: date) -> tuple[datetime, datetime]:
    start_local = datetime(day.year, day.month, day.day, tzinfo=MEXICO_TZ)
    end_local = start_local + timedelta(days=1)
    start_utc = start_local.astimezone(timezone.utc).replace(tzinfo=None)
    end_utc = end_local.astimezone(timezone.utc).replace(tzinfo=None)
    return start_utc, end_utc


def build_dashboard(
    db: Session, business_id: int, target_day: date | None = None, days: int = 7
) -> DashboardOut:
    target = target_day or datetime.now(MEXICO_TZ).date()
    start_day = target - timedelta(days=days - 1)
    range_start, _ = _day_bounds_utc(start_day)
    _, range_end = _day_bounds_utc(target)

    paid_sales = list(
        db.scalars(
            select(Sale).where(
                Sale.business_id == business_id,
                Sale.status == "paid",
                Sale.confirmed_at.is_not(None),
                Sale.confirmed_at >= range_start,
                Sale.confirmed_at < range_end,
            )
        ).all()
    )

    today_start, today_end = _day_bounds_utc(target)
    today_sales = [s for s in paid_sales if today_start <= s.confirmed_at < today_end]
    revenue = sum(s.total_cents for s in today_sales)
    count = len(today_sales)

    top_rows = db.execute(
        select(
            SaleItem.concept,
            func.sum(SaleItem.quantity),
            func.sum(SaleItem.subtotal_cents),
        )
        .join(Sale, SaleItem.sale_id == Sale.id)
        .where(
            Sale.business_id == business_id,
            Sale.status == "paid",
            Sale.confirmed_at >= today_start,
            Sale.confirmed_at < today_end,
        )
        .group_by(SaleItem.concept)
        .order_by(func.sum(SaleItem.subtotal_cents).desc())
        .limit(5)
    ).all()

    codi_count = sum(1 for s in today_sales if s.payment_method == "codi")
    pending_count = (
        db.scalar(
            select(func.count(Payment.id)).where(
                Payment.business_id == business_id, Payment.status == "pending"
            )
        )
        or 0
    )

    buckets: dict[str, list[Sale]] = {}
    for offset in range(days):
        day = start_day + timedelta(days=offset)
        buckets[day.isoformat()] = []
    for sale in paid_sales:
        key = sale.confirmed_at.date().isoformat()
        if key in buckets:
            buckets[key].append(sale)

    evolution = [
        EvolutionPoint(
            date=day,
            revenue_cents=sum(s.total_cents for s in items),
            sales_count=len(items),
        )
        for day, items in buckets.items()
    ]

    return DashboardOut(
        date=target.isoformat(),
        confirmed_revenue_cents=revenue,
        sales_count=count,
        avg_ticket_cents=(round(revenue / count) if count else 0),
        top_products=[
            TopProduct(name=row[0], quantity=int(row[1] or 0), revenue_cents=int(row[2] or 0))
            for row in top_rows
        ],
        codi_confirmed_count=codi_count,
        pending_payments_count=int(pending_count),
        sales_evolution=evolution,
    )


@router.get("/today", response_model=DashboardOut)
def dashboard_today(
    user: User = Depends(get_current_user), db: Session = Depends(get_db)
) -> DashboardOut:
    return build_dashboard(db, user.business_id)


@router.get("/summary", response_model=DashboardOut)
def dashboard_summary(
    days: int = Query(default=7, ge=1, le=90),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> DashboardOut:
    return build_dashboard(db, user.business_id, days=days)
