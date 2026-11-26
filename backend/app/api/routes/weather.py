import uuid
from datetime import datetime
from zoneinfo import ZoneInfo

from fastapi import APIRouter, HTTPException

from app.api.deps import DB, CurrentUser, get_owned_farm
from app.schemas import CurrentWeatherOut, ForecastDay, ForecastOut
from app.services.weather import WeatherUnavailable, get_weather

router = APIRouter(prefix="/weather", tags=["weather"])


def _bundle(db, user, farm_id):
    farm = get_owned_farm(db, user, farm_id)
    try:
        return farm, get_weather(db, farm)
    except WeatherUnavailable:
        raise HTTPException(
            status_code=503,
            detail={"code": "weather_unavailable", "message": "Weather provider unavailable and no cached data"},
        ) from None


def _meta(b) -> dict:
    return {"provider": b.provider, "source_label": b.source_label, "is_demo": b.is_demo,
            "fetched_at": b.fetched_at, "stale": b.stale}


@router.get("/current", response_model=CurrentWeatherOut)
def current(farm_id: uuid.UUID, user: CurrentUser, db: DB) -> CurrentWeatherOut:
    farm, b = _bundle(db, user, farm_id)
    c = b.current
    return CurrentWeatherOut(
        farm_id=farm.id, observed_at=datetime.fromisoformat(c["observed_at"]),
        temperature_c=c["temperature"], relative_humidity=c["humidity"],
        precipitation_mm=c["precipitation"], wind_speed_kmh=c.get("wind_speed"), **_meta(b),
    )


@router.get("/forecast", response_model=ForecastOut)
def forecast(farm_id: uuid.UUID, user: CurrentUser, db: DB) -> ForecastOut:
    farm, b = _bundle(db, user, farm_id)
    today = datetime.now(ZoneInfo(farm.timezone)).date().isoformat()
    days = [ForecastDay(**d) for d in b.daily(farm.timezone) if d["date"] >= today]
    return ForecastOut(farm_id=farm.id, timezone=farm.timezone, days=days, **_meta(b))
