from __future__ import annotations

from fastapi import APIRouter, Depends, HTTPException, Request, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.config import Settings
from app.core.deps import get_current_user, get_db
from app.core.security import create_access_token, hash_password, verify_password
from app.models.models import Business, Product, User
from app.schemas.schemas import AuthResponse, LoginRequest, RegisterRequest, UserOut
from app.routers.sales import seed_catalog

router = APIRouter(prefix="/api/auth", tags=["auth"])


def _auth_response(user: User, business: Business, settings: Settings) -> AuthResponse:
    token = create_access_token(
        user_id=user.id,
        business_id=business.id,
        secret=settings.jwt_secret,
        expires_minutes=settings.jwt_expire_minutes,
    )
    return AuthResponse(
        access_token=token,
        user=UserOut.model_validate(user),
        business=_business_out(business),
    )


def _business_out(business: Business):
    from app.schemas.schemas import BusinessOut

    return BusinessOut.model_validate(business)


@router.post("/register", response_model=AuthResponse, status_code=status.HTTP_201_CREATED)
def register(
    payload: RegisterRequest, request: Request, db: Session = Depends(get_db)
) -> AuthResponse:
    settings: Settings = request.app.state.settings
    email = str(payload.email).strip().lower()
    existing = db.scalar(select(User).where(func.lower(User.email) == email))
    if existing is not None:
        raise HTTPException(status_code=409, detail="Ya existe una cuenta con este correo")

    business = Business(
        name=payload.business_name,
        business_type=payload.business_type,
        configuration={"currency": "MXN", "country": "MX", "locale": "es_MX"},
    )
    db.add(business)
    db.flush()
    user = User(
        business_id=business.id,
        name=payload.name,
        email=email,
        password_hash=hash_password(payload.password),
        role="owner",
    )
    db.add(user)
    db.flush()
    seed_catalog(db, business.id)
    db.commit()
    db.refresh(user)
    db.refresh(business)
    return _auth_response(user, business, settings)


@router.post("/login", response_model=AuthResponse)
def login(payload: LoginRequest, request: Request, db: Session = Depends(get_db)) -> AuthResponse:
    settings: Settings = request.app.state.settings
    email = str(payload.email).strip().lower()
    user = db.scalar(select(User).where(func.lower(User.email) == email))
    if user is None or not verify_password(payload.password, user.password_hash):
        raise HTTPException(status_code=401, detail="Correo o contraseña incorrectos")
    business = db.get(Business, user.business_id)
    if business is None:
        raise HTTPException(status_code=404, detail="Comercio no encontrado")
    return _auth_response(user, business, settings)


@router.get("/me", response_model=AuthResponse)
def me(
    request: Request,
    user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> AuthResponse:
    settings: Settings = request.app.state.settings
    business = db.get(Business, user.business_id)
    if business is None:
        raise HTTPException(status_code=404, detail="Comercio no encontrado")
    return _auth_response(user, business, settings)
