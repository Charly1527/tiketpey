from __future__ import annotations

from datetime import datetime, timezone
from typing import Literal

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator, model_validator


def to_epoch(value: datetime | None) -> int | None:
    if value is None:
        return None
    if value.tzinfo is None:
        value = value.replace(tzinfo=timezone.utc)
    return int(value.timestamp())


# ---------- Auth / business ----------


class RegisterRequest(BaseModel):
    business_name: str = Field(min_length=2, max_length=120)
    business_type: str = Field(default="Otro", min_length=2, max_length=60)
    name: str = Field(min_length=2, max_length=120)
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)

    @field_validator("business_name", "business_type", "name")
    @classmethod
    def strip_text(cls, value: str) -> str:
        return value.strip()


class LoginRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=1, max_length=128)


class UserOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    business_id: int
    name: str
    email: EmailStr
    role: str
    created_at: int

    @field_validator("created_at", mode="before")
    @classmethod
    def _epoch(cls, value):
        return to_epoch(value) if isinstance(value, datetime) else value


class BusinessOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    name: str
    business_type: str
    configuration: dict
    created_at: int

    @field_validator("created_at", mode="before")
    @classmethod
    def _epoch(cls, value):
        return to_epoch(value) if isinstance(value, datetime) else value


class BusinessUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=2, max_length=120)
    business_type: str | None = Field(default=None, min_length=2, max_length=60)
    configuration: dict | None = None


class AuthResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    user: UserOut
    business: BusinessOut


# ---------- Products ----------


class ProductCreate(BaseModel):
    name: str = Field(min_length=1, max_length=80)
    category: str = Field(default="General", min_length=1, max_length=60)
    price_cents: int = Field(ge=0, le=100_000_000)
    active: bool = True

    @field_validator("name", "category")
    @classmethod
    def strip_text(cls, value: str) -> str:
        return value.strip()


class ProductUpdate(BaseModel):
    name: str | None = Field(default=None, min_length=1, max_length=80)
    category: str | None = Field(default=None, min_length=1, max_length=60)
    price_cents: int | None = Field(default=None, ge=0, le=100_000_000)
    active: bool | None = None

    @field_validator("name", "category")
    @classmethod
    def strip_text(cls, value: str | None) -> str | None:
        return value.strip() if isinstance(value, str) else value


class ProductOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    business_id: int
    name: str
    category: str
    price_cents: int
    active: bool
    created_at: int
    updated_at: int

    @field_validator("created_at", "updated_at", mode="before")
    @classmethod
    def _epoch(cls, value):
        return to_epoch(value) if isinstance(value, datetime) else value


# ---------- Sales ----------


class SaleItemIn(BaseModel):
    product_id: int | None = None
    concept: str | None = Field(default=None, max_length=120)
    quantity: int = Field(ge=1, le=999)
    unit_price_cents: int | None = Field(default=None, ge=0, le=100_000_000)

    @model_validator(mode="after")
    def validate_concept_or_product(self):
        if self.product_id is None:
            if not self.concept or not self.concept.strip():
                raise ValueError("El concepto es obligatorio para productos libres")
            if self.unit_price_cents is None:
                raise ValueError("El precio unitario es obligatorio para productos libres")
        return self


class SaleCreate(BaseModel):
    items: list[SaleItemIn] = Field(min_length=1, max_length=100)


class SaleItemOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    product_id: int | None
    concept: str
    quantity: int
    unit_price_cents: int
    subtotal_cents: int


class PaymentOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    sale_id: int
    business_id: int
    status: str
    expected_amount_cents: int
    currency: str
    reference: str
    qr_string: str | None = None
    pey_qr_id: str | None = None
    provider_mode: str
    provider_transaction_id: str | None = None
    last_error: str | None = None
    created_at: int
    expires_at: int
    confirmed_at: int | None = None
    last_checked_at: int | None = None

    @field_validator(
        "created_at", "expires_at", "confirmed_at", "last_checked_at", mode="before"
    )
    @classmethod
    def _epoch(cls, value):
        return to_epoch(value) if isinstance(value, datetime) else value


class SaleOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    folio: str
    business_id: int
    user_id: int | None
    created_at: int
    total_cents: int
    status: str
    payment_method: str | None
    confirmed_at: int | None
    items: list[SaleItemOut] = []
    payment: PaymentOut | None = None

    @field_validator("created_at", "confirmed_at", mode="before")
    @classmethod
    def _epoch(cls, value):
        return to_epoch(value) if isinstance(value, datetime) else value


class PaymentCreate(BaseModel):
    sale_id: int


class SimulatePaymentRequest(BaseModel):
    amount_cents: int | None = Field(default=None, ge=1)
    currency: str = "MXN"
    status: Literal["PAID", "PENDING"] = "PAID"


class ReceiptOut(BaseModel):
    business_name: str
    business_type: str
    folio: str
    date: int
    items: list[SaleItemOut]
    total_cents: int
    payment_method: str | None
    status: str
    confirmed: bool
    reference: str | None
    disclaimer: str
    receipt_text: str


# ---------- Dashboard ----------


class TopProduct(BaseModel):
    name: str
    quantity: int
    revenue_cents: int


class EvolutionPoint(BaseModel):
    date: str
    revenue_cents: int
    sales_count: int


class DashboardOut(BaseModel):
    date: str
    confirmed_revenue_cents: int
    sales_count: int
    avg_ticket_cents: int
    top_products: list[TopProduct]
    codi_confirmed_count: int
    pending_payments_count: int
    sales_evolution: list[EvolutionPoint]


class HealthOut(BaseModel):
    status: str
    app_name: str
    app_version: str
    app_env: str
    provider_mode: str
    provider_ready: bool
    time: int
