import uuid
from datetime import datetime
from typing import Literal
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator

Severity = Literal["low", "moderate", "high"]


class ORM(BaseModel):
    model_config = ConfigDict(from_attributes=True)


# ---------- auth ----------
# The JSON field is "password"; the Python attribute is `credential`.
class RegisterIn(BaseModel):
    email: EmailStr
    credential: str = Field(alias="password", min_length=8, max_length=128)
    display_name: str = Field(min_length=1, max_length=120)
    preferred_language: str = Field(default="en", pattern=r"^[a-z]{2}(-[A-Z]{2})?$")


class LoginIn(BaseModel):
    email: EmailStr
    credential: str = Field(alias="password", min_length=1, max_length=128)


class GoogleLoginIn(BaseModel):
    id_token: str = Field(min_length=20, max_length=8192)


class SupabaseLoginIn(BaseModel):
    access_token: str = Field(min_length=20, max_length=16384)


class TokenOut(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expires_in: int


# ---------- user ----------
class UserOut(ORM):
    id: uuid.UUID
    email: str | None
    display_name: str
    preferred_language: str
    notifications_enabled: bool
    min_alert_severity: Severity
    photo_training_consent: bool
    created_at: datetime


class UserUpdate(BaseModel):
    display_name: str | None = Field(default=None, min_length=1, max_length=120)
    preferred_language: str | None = Field(default=None, pattern=r"^[a-z]{2}(-[A-Z]{2})?$")
    notifications_enabled: bool | None = None
    min_alert_severity: Severity | None = None
    photo_training_consent: bool | None = None


# ---------- crops ----------
class CropClassOut(BaseModel):
    index: int
    code: str
    display_name: str
    is_healthy: bool


class CropOut(ORM):
    code: str
    display_name: str
    class_map_version: str
    classes: list[CropClassOut]


# ---------- farms ----------
class FarmIn(BaseModel):
    name: str = Field(min_length=1, max_length=120)
    latitude: float = Field(ge=-90, le=90)
    longitude: float = Field(ge=-180, le=180)
    coarse_location: str | None = Field(default=None, max_length=120)
    timezone: str = "UTC"
    default_crop_code: str = "tomato"

    @field_validator("timezone")
    @classmethod
    def _tz(cls, v: str) -> str:
        try:
            ZoneInfo(v)
        except (ZoneInfoNotFoundError, ValueError) as exc:
            raise ValueError("unknown IANA timezone") from exc
        return v


class FarmOut(ORM):
    """Precise coordinates are never returned; only coarse (~11 km) ones."""

    id: uuid.UUID
    name: str
    coarse_location: str | None
    coarse_latitude: float
    coarse_longitude: float
    timezone: str
    default_crop_code: str
    created_at: datetime


# ---------- diagnoses ----------
class DiagnosisSyncItem(BaseModel):
    client_id: str = Field(min_length=8, max_length=64, pattern=r"^[A-Za-z0-9_-]+$")
    crop_code: str
    farm_id: uuid.UUID | None = None
    predicted_class: str | None = None
    confidence: float = Field(ge=0, le=1)
    abstained: bool
    abstain_reason: str | None = Field(default=None, max_length=64)
    model_version: str = Field(min_length=1, max_length=64)
    quality_flags: list[str] = Field(default_factory=list, max_length=16)
    captured_at: datetime

    @field_validator("captured_at")
    @classmethod
    def _aware(cls, v: datetime) -> datetime:
        if v.tzinfo is None:
            raise ValueError("captured_at must include a timezone offset (UTC recommended)")
        return v


class DiagnosisSyncIn(BaseModel):
    items: list[DiagnosisSyncItem] = Field(min_length=1, max_length=200)


class DiagnosisOut(BaseModel):
    id: uuid.UUID
    client_id: str
    crop_code: str
    farm_id: uuid.UUID | None
    predicted_class: str | None
    confidence: float
    abstained: bool
    abstain_reason: str | None
    model_version: str
    quality_flags: list[str]
    captured_at: datetime
    synced_at: datetime


class SyncResultItem(BaseModel):
    client_id: str
    status: Literal["created", "duplicate", "rejected"]
    id: uuid.UUID | None = None
    error: str | None = None


class DiagnosisSyncOut(BaseModel):
    results: list[SyncResultItem]


class DiagnosisPage(BaseModel):
    items: list[DiagnosisOut]
    next_before: datetime | None


# ---------- weather ----------
class WeatherMeta(BaseModel):
    provider: str
    source_label: str
    is_demo: bool
    fetched_at: datetime
    stale: bool


class CurrentWeatherOut(WeatherMeta):
    farm_id: uuid.UUID
    observed_at: datetime
    temperature_c: float | None
    relative_humidity: float | None
    precipitation_mm: float | None
    wind_speed_kmh: float | None


class ForecastDay(BaseModel):
    date: str
    t_min: float | None
    t_max: float | None
    precipitation_mm: float | None
    mean_rh: float | None
    hours: int


class ForecastOut(WeatherMeta):
    farm_id: uuid.UUID
    timezone: str
    days: list[ForecastDay]


# ---------- risk ----------
class RiskPredictIn(BaseModel):
    farm_id: uuid.UUID
    crop_code: str = "tomato"
    horizon_days: int = Field(default=5, ge=1, le=7)


class DiseaseRiskOut(BaseModel):
    disease_code: str
    risk_level: Severity
    score: float | None
    drivers: dict


class RiskPredictOut(BaseModel):
    farm_id: uuid.UUID
    crop_code: str
    horizon_days: int
    status: Literal["ok", "unavailable"]
    risk_level: Severity | Literal["unavailable"]
    score: float | None
    target_disease: str | None
    diseases: list[DiseaseRiskOut]
    method: str
    model_version: str
    weather_source: str
    weather_is_demo: bool
    weather_stale: bool
    generated_at: datetime
    disclaimer: str


# ---------- advisory ----------
class AdvisoryIn(BaseModel):
    crop_code: str = "tomato"
    predicted_class: str | None = None
    abstained: bool | None = None
    risk_level: Severity | Literal["unavailable"] = "unavailable"


class AdvisoryOut(BaseModel):
    diagnosis_state: str
    risk_state: str
    advisory_key: str
    priority: int
    shows_diagnosis: bool
    actions: list[str]
    decision_rules_version: str


# ---------- alerts ----------
class AlertOut(ORM):
    id: uuid.UUID
    farm_id: uuid.UUID | None
    severity: Severity
    message_key: str
    params: dict
    created_at: datetime
    read_at: datetime | None


# ---------- devices ----------
class DeviceIn(BaseModel):
    platform: Literal["android", "ios", "web"] = "android"
    fcm_token: str = Field(min_length=20, max_length=512)


class DeviceOut(ORM):
    id: uuid.UUID
    platform: str
    created_at: datetime


# ---------- assistant ----------
class ChatTurnIn(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(min_length=1, max_length=4000)


class AssistantChatIn(BaseModel):
    message: str = Field(min_length=1, max_length=1000)
    crop_code: str = "tomato"
    predicted_class: str | None = None
    confidence: float | None = Field(default=None, ge=0, le=1)
    abstained: bool | None = None
    risk_level: str | None = None
    history: list[ChatTurnIn] = Field(default_factory=list, max_length=20)


class SourceRefOut(BaseModel):
    title: str
    org: str
    url: str


class AssistantChatOut(BaseModel):
    reply: str
    topic: str
    sources: list[SourceRefOut]
    follow_up_questions: list[str]
    disclaimer: str
