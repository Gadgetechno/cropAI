"""Alert creation with user preferences and deduplication."""

from datetime import datetime
from zoneinfo import ZoneInfo

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.db.models import Alert, Farm, User
from app.services import push

SEVERITY_ORDER = {"low": 0, "moderate": 1, "high": 2}


def maybe_create_risk_alert(
    db: Session, user: User, farm: Farm, disease_code: str, level: str, horizon_days: int, now: datetime
) -> Alert | None:
    """Create at most one alert per farm/disease/level/local-day, if it meets the user's threshold."""
    if level == "low" or SEVERITY_ORDER[level] < SEVERITY_ORDER.get(user.min_alert_severity, 1):
        return None
    local_day = now.astimezone(ZoneInfo(farm.timezone)).date().isoformat()
    dedup_key = f"risk:{farm.id}:{disease_code}:{level}:{local_day}"
    if db.scalar(select(Alert.id).where(Alert.dedup_key == dedup_key)) is not None:
        return None

    alert = Alert(
        user_id=user.id,
        farm_id=farm.id,
        severity=level,
        message_key=f"risk_{level}",
        params={"disease_code": disease_code, "horizon_days": horizon_days, "farm_id": str(farm.id)},
        dedup_key=dedup_key,
        created_at=now,
    )
    db.add(alert)
    try:
        db.commit()
    except IntegrityError:  # concurrent duplicate
        db.rollback()
        return None

    if user.notifications_enabled:
        push.send_to_user(
            db,
            user.id,
            {"type": "risk_alert", "alert_id": str(alert.id), "message_key": alert.message_key,
             "disease_code": disease_code, "severity": level},
        )
    return alert
