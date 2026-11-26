"""Weather acquisition with caching and explicit stale/unavailable states.

Privacy: only the farm's *coarse* coordinates (rounded to 0.1 deg, ~11 km) are ever sent to a provider.
"""

import hashlib
import logging
import math
import random
from dataclasses import dataclass
from datetime import datetime, timedelta, timezone
from statistics import mean
from zoneinfo import ZoneInfo

import httpx
from sqlalchemy import delete, select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.db.models import Farm, WeatherSnapshot, utcnow

logger = logging.getLogger(__name__)

OPEN_METEO_URL = "https://api.open-meteo.com/v1/forecast"
SOURCE_LABELS = {"open_meteo": "Open-Meteo", "demo": "DEMO data (synthetic, not real weather)"}
SNAPSHOT_RETENTION = timedelta(days=7)


class WeatherUnavailable(Exception):
    pass


@dataclass
class WeatherBundle:
    provider: str
    is_demo: bool
    fetched_at: datetime
    current: dict
    hourly: list[dict]
    stale: bool = False

    @property
    def source_label(self) -> str:
        return SOURCE_LABELS.get(self.provider, self.provider)

    def daily(self, tz_name: str) -> list[dict]:
        tz = ZoneInfo(tz_name)
        groups: dict = {}
        for h in self.hourly:
            local_day = datetime.fromisoformat(h["time"]).astimezone(tz).date()
            groups.setdefault(local_day, []).append(h)
        out = []
        for day in sorted(groups):
            hours = groups[day]
            temps = [x["temperature"] for x in hours if x["temperature"] is not None]
            rhs = [x["humidity"] for x in hours if x["humidity"] is not None]
            rain = [x["precipitation"] for x in hours if x["precipitation"] is not None]
            out.append(
                {
                    "date": day.isoformat(),
                    "t_min": round(min(temps), 1) if temps else None,
                    "t_max": round(max(temps), 1) if temps else None,
                    "precipitation_mm": round(sum(rain), 1) if rain else None,
                    "mean_rh": round(mean(rhs)) if rhs else None,
                    "hours": len(hours),
                }
            )
        return out


def _utc_iso(naive_gmt: str) -> str:
    return datetime.fromisoformat(naive_gmt).replace(tzinfo=timezone.utc).isoformat()


def fetch_open_meteo(lat: float, lon: float) -> WeatherBundle:
    params = {
        "latitude": round(lat, 1),
        "longitude": round(lon, 1),
        "current": "temperature_2m,relative_humidity_2m,precipitation,wind_speed_10m",
        "hourly": "temperature_2m,relative_humidity_2m,precipitation",
        "timezone": "GMT",
        "past_days": 1,
        "forecast_days": 8,
        "wind_speed_unit": "kmh",
    }
    resp = httpx.get(OPEN_METEO_URL, params=params, timeout=get_settings().weather_timeout_seconds)
    resp.raise_for_status()
    data = resp.json()
    cur = data["current"]
    current = {
        "observed_at": _utc_iso(cur["time"]),
        "temperature": cur.get("temperature_2m"),
        "humidity": cur.get("relative_humidity_2m"),
        "precipitation": cur.get("precipitation"),
        "wind_speed": cur.get("wind_speed_10m"),
    }
    hh = data["hourly"]
    hourly = [
        {"time": _utc_iso(t), "temperature": a, "humidity": b, "precipitation": c}
        for t, a, b, c in zip(hh["time"], hh["temperature_2m"], hh["relative_humidity_2m"], hh["precipitation"])
    ]
    return WeatherBundle("open_meteo", False, utcnow(), current, hourly)


def generate_demo(farm_id: str, now: datetime | None = None) -> WeatherBundle:
    """Deterministic synthetic weather for demos/tests only. Always flagged is_demo=True."""
    now = (now or utcnow()).replace(minute=0, second=0, microsecond=0)
    start = now - timedelta(hours=24)
    hourly = []
    for i in range(24 * 9):
        t = start + timedelta(hours=i)
        seed = int(hashlib.sha256(f"{farm_id}:{t.date()}".encode()).hexdigest()[:8], 16)
        rnd = random.Random(seed)
        wet = rnd.random() < 0.4
        base = 15 + rnd.random() * 10
        phase = math.sin(2 * math.pi * (t.hour - 9) / 24)
        temp = round(base + 5 * phase, 1)
        rh = round(min(100.0, max(20.0, (95 if wet else 68) - 10 * phase)), 0)
        rain = round(0.5 + rnd.random() * 2, 1) if wet and t.hour % 6 == 0 else 0.0
        hourly.append({"time": t.isoformat(), "temperature": temp, "humidity": rh, "precipitation": rain})
    cur = next(h for h in hourly if h["time"] == now.isoformat())
    current = {
        "observed_at": cur["time"],
        "temperature": cur["temperature"],
        "humidity": cur["humidity"],
        "precipitation": cur["precipitation"],
        "wind_speed": 8.0,
    }
    return WeatherBundle("demo", True, utcnow(), current, hourly)


def _from_snapshot(snap: WeatherSnapshot, force_stale: bool) -> WeatherBundle:
    stale_after = timedelta(minutes=get_settings().weather_stale_minutes)
    return WeatherBundle(
        provider=snap.provider,
        is_demo=snap.is_demo,
        fetched_at=snap.fetched_at,
        current=snap.payload["current"],
        hourly=snap.payload["hourly"],
        stale=force_stale or (utcnow() - snap.fetched_at) > stale_after,
    )


def get_weather(db: Session, farm: Farm) -> WeatherBundle:
    s = get_settings()
    latest = db.scalar(
        select(WeatherSnapshot)
        .where(WeatherSnapshot.farm_id == farm.id)
        .order_by(WeatherSnapshot.fetched_at.desc())
        .limit(1)
    )
    now = utcnow()
    if (
        latest is not None
        and latest.provider == s.weather_provider
        and now - latest.fetched_at < timedelta(minutes=s.weather_cache_minutes)
    ):
        return _from_snapshot(latest, force_stale=False)

    try:
        if s.weather_provider == "demo":
            bundle = generate_demo(str(farm.id), now)
        else:
            bundle = fetch_open_meteo(farm.coarse_latitude, farm.coarse_longitude)
    except (httpx.HTTPError, KeyError, ValueError, TypeError, StopIteration) as exc:
        logger.warning("weather fetch failed farm=%s provider=%s err=%s", farm.id, s.weather_provider, type(exc).__name__)
        if latest is not None:
            return _from_snapshot(latest, force_stale=True)
        raise WeatherUnavailable(s.weather_provider) from exc

    cur = bundle.current
    db.add(
        WeatherSnapshot(
            farm_id=farm.id,
            provider=bundle.provider,
            is_demo=bundle.is_demo,
            observed_at=datetime.fromisoformat(cur["observed_at"]),
            fetched_at=bundle.fetched_at,
            temperature=cur["temperature"],
            humidity=cur["humidity"],
            rainfall=cur["precipitation"],
            payload={"current": cur, "hourly": bundle.hourly},
        )
    )
    db.execute(
        delete(WeatherSnapshot).where(
            WeatherSnapshot.farm_id == farm.id, WeatherSnapshot.fetched_at < now - SNAPSHOT_RETENTION
        )
    )
    db.commit()
    return bundle
