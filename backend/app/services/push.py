"""Firebase Cloud Messaging. Optional: disabled unless a service-account file is configured."""

import logging
import uuid

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.db.models import Device

logger = logging.getLogger(__name__)
_app = None
_init_attempted = False


def _get_app():
    global _app, _init_attempted
    if _app is not None or _init_attempted:
        return _app
    _init_attempted = True
    path = get_settings().fcm_credentials_file
    if not path:
        return None
    try:
        import firebase_admin
        from firebase_admin import credentials

        _app = firebase_admin.initialize_app(credentials.Certificate(path), name="cropcare")
    except Exception as exc:  # noqa: BLE001 - push must never break the API
        logger.error("FCM init failed: %s", type(exc).__name__)
        _app = None
    return _app


def send_to_user(db: Session, user_id: uuid.UUID, data: dict[str, str]) -> int:
    app = _get_app()
    if app is None:
        return 0
    from firebase_admin import messaging

    sent = 0
    for device in db.scalars(select(Device).where(Device.user_id == user_id)).all():
        try:
            messaging.send(
                messaging.Message(token=device.fcm_token, data=data, android=messaging.AndroidConfig(priority="high")),
                app=app,
            )
            sent += 1
        except messaging.UnregisteredError:
            db.delete(device)
        except Exception as exc:  # noqa: BLE001
            # Never log the token itself.
            logger.warning("push failed device=%s err=%s", device.id, type(exc).__name__)
    db.commit()
    return sent
