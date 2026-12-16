from __future__ import annotations

from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from app.core.deps import get_business, get_current_user, get_db
from app.models.models import Business, User
from app.schemas.schemas import BusinessOut, BusinessUpdate

router = APIRouter(prefix="/api/business", tags=["business"])


@router.get("", response_model=BusinessOut)
def get_business_endpoint(business: Business = Depends(get_business)) -> Business:
    return business


@router.put("", response_model=BusinessOut)
def update_business(
    payload: BusinessUpdate,
    business: Business = Depends(get_business),
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> Business:
    if user.role != "owner":
        from fastapi import HTTPException

        raise HTTPException(status_code=403, detail="Solo el propietario puede editar el negocio")
    data = payload.model_dump(exclude_unset=True)
    if data.get("name") is not None:
        business.name = str(data["name"]).strip()
    if data.get("business_type") is not None:
        business.business_type = str(data["business_type"]).strip()
    if data.get("configuration") is not None:
        config = dict(business.configuration or {})
        config.update(data["configuration"])
        business.configuration = config
    db.commit()
    db.refresh(business)
    return business
