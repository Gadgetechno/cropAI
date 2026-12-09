from functools import lru_cache
from pathlib import Path
from typing import Annotated

from pydantic import field_validator, model_validator
from pydantic_settings import BaseSettings, NoDecode, SettingsConfigDict

_REPO_ROOT = Path(__file__).resolve().parents[3]
_BACKEND_ENV = Path(__file__).resolve().parents[2] / ".env"
DEV_SIGNING_KEY = "dev-only-insecure-signing-key-change-me-000000"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_prefix="CROPCARE_", env_file=(str(_BACKEND_ENV), ".env"), extra="ignore")

    env: str = "development"
    database_url: str = "sqlite:///./cropcare_dev.db"
    auto_create_tables: bool = True

    jwt_signing_key: str = DEV_SIGNING_KEY
    jwt_algorithm: str = "HS256"
    access_token_minutes: int = 60 * 24 * 7

    # Fernet key for precise farm coordinates. Outside production it is derived from the signing key.
    coords_encryption_key: str = ""

    shared_dir: Path = _REPO_ROOT / "shared"

    weather_provider: str = "open_meteo"  # open_meteo | demo
    weather_timeout_seconds: float = 10.0
    weather_cache_minutes: int = 30
    weather_stale_minutes: int = 180

    fcm_credentials_file: str = ""
    cors_origins: list[str] = []
    google_client_ids: Annotated[list[str], NoDecode] = []
    supabase_url: str = ""
    supabase_publishable_key: str = ""

    @field_validator("google_client_ids", mode="before")
    @classmethod
    def _parse_google_ids(cls, v: object) -> list[str]:
        if v is None or v == "":
            return []
        if isinstance(v, str):
            s = v.strip()
            if s.startswith("["):
                import json

                return [str(x).strip() for x in json.loads(s) if str(x).strip()]
            return [x.strip() for x in s.split(",") if x.strip()]
        return [str(x).strip() for x in v if str(x).strip()]  # type: ignore[union-attr]

    @model_validator(mode="after")
    def _check(self) -> "Settings":
        if self.env == "production":
            if self.jwt_signing_key == DEV_SIGNING_KEY or len(self.jwt_signing_key) < 32:
                raise ValueError("CROPCARE_JWT_SIGNING_KEY must be a strong random value (>= 32 chars) in production")
            if not self.coords_encryption_key:
                raise ValueError("CROPCARE_COORDS_ENCRYPTION_KEY is required in production")
        if self.weather_provider not in {"open_meteo", "demo"}:
            raise ValueError("CROPCARE_WEATHER_PROVIDER must be 'open_meteo' or 'demo'")
        return self


@lru_cache
def get_settings() -> Settings:
    return Settings()
