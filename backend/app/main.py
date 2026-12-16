from __future__ import annotations

import logging
import threading
import time
from collections import deque

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app.core.config import Settings, get_settings
from app.database.session import Database
from app.routers import auth, business, dashboard, health, payments, products, sales, webhooks
from app.routers import voice
from app.services.pey_client import HttpPeyClient, MockPeyClient

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
logger = logging.getLogger("tikepay")


def create_app(settings: Settings | None = None) -> FastAPI:
    settings = settings or get_settings()
    settings.validate_runtime()

    app = FastAPI(
        title=settings.app_name,
        version=settings.app_version,
        description=(
            "API de TikePay: punto de venta, ventas, cobros CoDi mediante Pey y reconciliación. "
            "Los importes monetarios se manejan en centavos enteros."
        ),
        docs_url="/docs",
        redoc_url="/redoc",
        openapi_url="/openapi.json",
    )

    db = Database(settings.database_url)
    db.create_all()

    if settings.pey_mock:
        pey_client = MockPeyClient()
        logger.warning("PEY_MOCK activo: los pagos son simulados, NO se usa la API real de Pey")
    else:
        pey_client = HttpPeyClient(
            api_key=settings.pey_api_key,
            base_url=settings.pey_base_url,
            timeout=settings.pey_timeout_seconds,
        )

    app.state.settings = settings
    app.state.db = db
    app.state.pey_client = pey_client
    app.state.rate_store = {}
    app.state.rate_lock = threading.Lock()

    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.cors_origin_list,
        allow_credentials=False,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    @app.middleware("http")
    async def rate_limit_middleware(request: Request, call_next):
        path = request.url.path
        if (
            path.startswith("/api/")
            and not path.startswith("/api/webhooks")
            and path != "/api/health"
        ):
            client_host = request.client.host if request.client else "unknown"
            is_auth = path.startswith("/api/auth/")
            limit = (
                settings.auth_rate_limit_per_minute
                if is_auth
                else settings.rate_limit_per_minute
            )
            key = (client_host, "auth" if is_auth else "api")
            now = time.monotonic()
            with app.state.rate_lock:
                bucket = app.state.rate_store.setdefault(key, deque())
                while bucket and bucket[0] < now - 60:
                    bucket.popleft()
                if len(bucket) >= limit:
                    return JSONResponse(
                        status_code=429,
                        content={"detail": "Demasiadas solicitudes. Intenta de nuevo en un minuto."},
                        headers={"Retry-After": "60"},
                    )
                bucket.append(now)
        return await call_next(request)

    @app.exception_handler(RequestValidationError)
    async def validation_exception_handler(request: Request, exc: RequestValidationError):
        errors = exc.errors()
        if errors:
            first = errors[0]
            location = ".".join(
                str(part) for part in first.get("loc", []) if part not in {"body", "query", "path"}
            )
            message = str(first.get("msg", "Datos inválidos"))
            detail = f"{location}: {message}" if location else message
        else:
            detail = "Datos inválidos"
        return JSONResponse(status_code=422, content={"detail": detail})

    app.include_router(health.router)
    app.include_router(auth.router)
    app.include_router(business.router)
    app.include_router(products.router)
    app.include_router(sales.router)
    app.include_router(payments.router)
    app.include_router(dashboard.router)
    app.include_router(webhooks.router)
    app.include_router(voice.router)

    @app.get("/", include_in_schema=False)
    def root():
        return {
            "name": settings.app_name,
            "version": settings.app_version,
            "docs": "/docs",
            "health": "/api/health",
        }

    return app


app = create_app()
