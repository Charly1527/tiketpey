from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException, Query, Response, status
from sqlalchemy import func, or_, select
from sqlalchemy.orm import Session

from app.core.deps import get_current_user, get_db
from app.models.models import Business, Product, User
from app.schemas.schemas import ProductCreate, ProductOut, ProductUpdate

router = APIRouter(prefix="/api/products", tags=["products"])


@router.get("", response_model=list[ProductOut])
def list_products(
    search: str | None = Query(default=None, max_length=80),
    category: str | None = Query(default=None, max_length=60),
    include_inactive: bool = False,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[Product]:
    query = select(Product).where(Product.business_id == user.business_id)
    if not include_inactive:
        query = query.where(Product.active.is_(True))
    if category:
        query = query.where(func.lower(Product.category) == category.strip().lower())
    if search:
        needle = f"%{search.strip().lower()}%"
        query = query.where(func.lower(Product.name).like(needle))
    return list(db.scalars(query.order_by(Product.name.asc())).all())


def _get_owned(db: Session, product_id: int, business_id: int) -> Product:
    product = db.get(Product, product_id)
    if product is None or product.business_id != business_id:
        raise HTTPException(status_code=404, detail="Producto no encontrado")
    return product


@router.post("", response_model=ProductOut, status_code=status.HTTP_201_CREATED)
def create_product(
    payload: ProductCreate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Product:
    duplicate = db.scalar(
        select(Product).where(
            Product.business_id == user.business_id,
            func.lower(Product.name) == payload.name.lower(),
        )
    )
    if duplicate is not None:
        raise HTTPException(status_code=409, detail="Ya existe un producto con ese nombre")
    product = Product(
        business_id=user.business_id,
        name=payload.name,
        category=payload.category,
        price_cents=payload.price_cents,
        active=payload.active,
    )
    db.add(product)
    db.commit()
    db.refresh(product)
    return product


@router.put("/{product_id}", response_model=ProductOut)
def update_product(
    product_id: int,
    payload: ProductUpdate,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Product:
    product = _get_owned(db, product_id, user.business_id)
    data = payload.model_dump(exclude_unset=True)
    if "name" in data and data["name"] is not None:
        duplicate = db.scalar(
            select(Product).where(
                Product.business_id == user.business_id,
                func.lower(Product.name) == data["name"].lower(),
                Product.id != product_id,
            )
        )
        if duplicate is not None:
            raise HTTPException(status_code=409, detail="Ya existe un producto con ese nombre")
    for field, value in data.items():
        if value is not None:
            setattr(product, field, value)
    db.commit()
    db.refresh(product)
    return product


@router.delete("/{product_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_product(
    product_id: int,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Response:
    product = _get_owned(db, product_id, user.business_id)
    # Soft-delete preserves historical sales and catalog integrity.
    product.active = False
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
