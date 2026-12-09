import uuid

from fastapi import APIRouter, HTTPException, status
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError

from app.api.deps import DB
from app.core.config import get_settings
from app.core.security import DUMMY_HASH, create_access_token, hash_password, verify_password
from app.db.models import User
from app.schemas import GoogleLoginIn, LoginIn, RegisterIn, TokenOut
from app.services.google_auth import verify_google_id_token

router = APIRouter(prefix="/auth", tags=["auth"])


def _token(user: User) -> TokenOut:
    token, expires_in = create_access_token(user.id)
    return TokenOut(access_token=token, expires_in=expires_in)


@router.post("/register", response_model=TokenOut, status_code=status.HTTP_201_CREATED)
def register(body: RegisterIn, db: DB) -> TokenOut:
    email = body.email.lower()
    if db.scalar(select(User.id).where(func.lower(User.email) == email)) is not None:
        raise HTTPException(status_code=409, detail="Email already registered")
    user = User(
        auth_uid=f"local:{uuid.uuid4()}",
        email=email,
        password_hash=hash_password(body.credential),
        display_name=body.display_name.strip(),
        preferred_language=body.preferred_language,
    )
    db.add(user)
    try:
        db.commit()
    except IntegrityError:
        db.rollback()
        raise HTTPException(status_code=409, detail="Email already registered") from None
    return _token(user)


@router.post("/login", response_model=TokenOut)
def login(body: LoginIn, db: DB) -> TokenOut:
    user = db.scalar(select(User).where(func.lower(User.email) == body.email.lower()))
    ok = verify_password(body.credential, user.password_hash if (user and user.password_hash) else DUMMY_HASH)
    if user is None or not ok:
        raise HTTPException(status_code=401, detail="Invalid email or password")
    return _token(user)


@router.post("/google", response_model=TokenOut)
def google_login(body: GoogleLoginIn, db: DB) -> TokenOut:
    settings = get_settings()
    if not settings.google_client_ids:
        raise HTTPException(
            status_code=503,
            detail="Google sign-in is not configured on the server (set CROPCARE_GOOGLE_CLIENT_IDS).",
        )
    try:
        claims = verify_google_id_token(body.id_token, settings.google_client_ids)
    except ValueError as exc:
        raise HTTPException(status_code=401, detail=str(exc)) from None

    auth_uid = f"google:{claims['sub']}"
    email = claims.get("email")
    email_norm = email.lower() if isinstance(email, str) and email else None

    user = db.scalar(select(User).where(User.auth_uid == auth_uid))
    if user is None and email_norm is not None:
        user = db.scalar(select(User).where(func.lower(User.email) == email_norm))
        if user is not None:
            user.auth_uid = auth_uid
            db.commit()

    if user is None:
        name = str(claims.get("name") or (email_norm.split("@")[0] if email_norm else "Farmer")).strip()[:120]
        user = User(
            auth_uid=auth_uid,
            email=email_norm,
            password_hash=None,
            display_name=name or "Farmer",
        )
        db.add(user)
        try:
            db.commit()
        except IntegrityError:
            db.rollback()
            user = db.scalar(select(User).where(User.auth_uid == auth_uid))
            if user is None and email_norm is not None:
                user = db.scalar(select(User).where(func.lower(User.email) == email_norm))
            if user is None:
                raise HTTPException(status_code=409, detail="Account conflict during Google sign-in") from None
    return _token(user)
