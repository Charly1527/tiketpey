from functools import lru_cache
from pathlib import Path

from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

BASE_DIR = Path(__file__).resolve().parents[2]


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=str(BASE_DIR / ".env"),
        env_file_encoding="utf-8",
        extra="ignore",
        case_sensitive=False,
    )

    app_env: str = "development"
    app_name: str = "TikePay API"
    app_version: str = "1.0.0"
    database_url: str = f"sqlite:///{BASE_DIR / 'tikepay.db'}"

    jwt_secret: str = "dev-insecure-secret-change-me"
    jwt_expire_minutes: int = 60 * 24 * 7

    pey_api_key: str = ""
    pey_base_url: str = "https://api.pey.mx"
    pey_webhook_secret: str = ""
    pey_mock: bool = False
    pey_qr_expiration_seconds: int = 600
    pey_timeout_seconds: float = 15.0

    cors_origins: str = "*"
    rate_limit_per_minute: int = 300
    auth_rate_limit_per_minute: int = 30

    @field_validator("app_env")
    @classmethod
    def normalize_env(cls, value: str) -> str:
        return value.strip().lower()

    @property
    def is_production(self) -> bool:
        return self.app_env == "production"

    @property
    def provider_mode(self) -> str:
        return "mock" if self.pey_mock else "pey"

    @property
    def cors_origin_list(self) -> list[str]:
        if self.cors_origins.strip() == "*":
            return ["*"]
        return [origin.strip() for origin in self.cors_origins.split(",") if origin.strip()]

    def validate_runtime(self) -> None:
        if self.is_production:
            if self.jwt_secret in {"", "dev-insecure-secret-change-me"} or len(self.jwt_secret) < 32:
                raise RuntimeError("JWT_SECRET debe tener al menos 32 caracteres en producción")
            if self.pey_mock:
                raise RuntimeError("PEY_MOCK no puede estar activo en producción")
            if not self.pey_api_key:
                raise RuntimeError("PEY_API_KEY es obligatoria en producción")
            if not self.pey_webhook_secret:
                raise RuntimeError("PEY_WEBHOOK_SECRET es obligatorio en producción")


@lru_cache
def get_settings() -> Settings:
    return Settings()
