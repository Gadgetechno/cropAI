import base64
import hashlib
import hmac
import os
import uuid
from datetime import datetime, timedelta, timezone
from functools import lru_cache

import jwt
from cryptography.fernet import Fernet

from app.core.config import get_settings

_PBKDF2_ITERATIONS = 310_000


def hash_password(plain: str) -> str:
    salt = os.urandom(16)
    dk = hashlib.pbkdf2_hmac("sha256", plain.encode("utf-8"), salt, _PBKDF2_ITERATIONS)
    return "pbkdf2_sha256${}${}${}".format(
        _PBKDF2_ITERATIONS, base64.b64encode(salt).decode(), base64.b64encode(dk).decode()
    )


def verify_password(plain: str, stored: str | None) -> bool:
    if not stored:
        return False
    try:
        algo, iterations, salt_b64, dk_b64 = stored.split("$")
    except ValueError:
        return False
    if algo != "pbkdf2_sha256":
        return False
    dk = hashlib.pbkdf2_hmac("sha256", plain.encode("utf-8"), base64.b64decode(salt_b64), int(iterations))
    return hmac.compare_digest(dk, base64.b64decode(dk_b64))


# Used to equalise login timing when the account does not exist.
DUMMY_HASH = hash_password("timing-equaliser-not-a-real-credential")


def create_access_token(user_id: uuid.UUID) -> tuple[str, int]:
    s = get_settings()
    now = datetime.now(timezone.utc)
    payload = {
        "sub": str(user_id),
        "typ": "access",
        "iat": now,
        "exp": now + timedelta(minutes=s.access_token_minutes),
    }
    return jwt.encode(payload, s.jwt_signing_key, algorithm=s.jwt_algorithm), s.access_token_minutes * 60


def decode_access_token(token: str) -> uuid.UUID | None:
    s = get_settings()
    try:
        payload = jwt.decode(token, s.jwt_signing_key, algorithms=[s.jwt_algorithm])
        if payload.get("typ") != "access":
            return None
        return uuid.UUID(payload["sub"])
    except (jwt.PyJWTError, KeyError, ValueError):
        return None


@lru_cache
def _fernet() -> Fernet:
    s = get_settings()
    key = s.coords_encryption_key
    if not key:
        # Development fallback only (production requires an explicit key, see config).
        digest = hashlib.sha256(b"cropcare-coords:" + s.jwt_signing_key.encode()).digest()
        key = base64.urlsafe_b64encode(digest).decode()
    return Fernet(key.encode())


def encrypt_coordinates(latitude: float, longitude: float) -> str:
    return _fernet().encrypt(f"{latitude:.6f},{longitude:.6f}".encode()).decode()


def decrypt_coordinates(token: str) -> tuple[float, float]:
    lat, lon = _fernet().decrypt(token.encode()).decode().split(",")
    return float(lat), float(lon)
