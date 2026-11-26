import uuid

from fastapi import APIRouter, HTTPException, Query, status
from sqlalchemy import select

from app.api.deps import DB, CurrentUser
from app.db.models import Alert, Device, utcnow
from app.schemas import AlertOut, DeviceIn, DeviceOut

router = APIRouter(tags=["alerts"])


@router.get("/alerts", response_model=list[AlertOut])
def list_alerts(
    user: CurrentUser, db: DB, unread_only: bool = False, limit: int = Query(default=50, ge=1, le=200)
) -> list[AlertOut]:
    q = select(Alert).where(Alert.user_id == user.id)
    if unread_only:
        q = q.where(Alert.read_at.is_(None))
    return [AlertOut.model_validate(a) for a in db.scalars(q.order_by(Alert.created_at.desc()).limit(limit)).all()]


@router.post("/alerts/{alert_id}/read", response_model=AlertOut)
def mark_read(alert_id: uuid.UUID, user: CurrentUser, db: DB) -> AlertOut:
    alert = db.scalar(select(Alert).where(Alert.id == alert_id, Alert.user_id == user.id))
    if alert is None:
        raise HTTPException(status_code=404, detail="Alert not found")
    if alert.read_at is None:
        alert.read_at = utcnow()
        db.commit()
    return AlertOut.model_validate(alert)


@router.post("/devices", response_model=DeviceOut, status_code=status.HTTP_201_CREATED)
def register_device(body: DeviceIn, user: CurrentUser, db: DB) -> DeviceOut:
    """Upsert by token. A token re-registered by another account is moved to the current user."""
    device = db.scalar(select(Device).where(Device.fcm_token == body.fcm_token))
    if device is None:
        device = Device(user_id=user.id, platform=body.platform, fcm_token=body.fcm_token)
        db.add(device)
    else:
        device.user_id = user.id
        device.platform = body.platform
        device.last_seen_at = utcnow()
    db.commit()
    return DeviceOut.model_validate(device)


@router.delete("/devices/{device_id}", status_code=204)
def unregister_device(device_id: uuid.UUID, user: CurrentUser, db: DB) -> None:
    device = db.scalar(select(Device).where(Device.id == device_id, Device.user_id == user.id))
    if device is None:
        raise HTTPException(status_code=404, detail="Device not found")
    db.delete(device)
    db.commit()
