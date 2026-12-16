from __future__ import annotations

from datetime import datetime, timezone

from fastapi import APIRouter, Request

from app.core.config import Settings
from app.schemas.schemas import HealthOut

router = APIRouter(prefix="/api", tags=["health"])


@router.get("/health", response_model=HealthOut)
def health(request: Request) -> HealthOut:
    settings: Settings = request.app.state.settings
    provider_ready = bool(settings.pey_mock or settings.pey_api_key)
    return HealthOut(
        status="ok",
        app_name=settings.app_name,
        app_version=settings.app_version,
        app_env=settings.app_env,
        provider_mode=settings.provider_mode,
        provider_ready=provider_ready,
        time=int(datetime.now(timezone.utc).timestamp()),
    )
