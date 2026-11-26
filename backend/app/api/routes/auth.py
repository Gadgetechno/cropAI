"""Authentication routes."""

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.api.deps import get_db
from app.schemas import LoginIn, RegisterIn, TokenOut, UserOut
from app.services.auth_service import AuthService

router = APIRouter(prefix="/api/v1/auth", tags=["auth"])


@router.post("/register", response_model=dict, status_code=status.HTTP_201_CREATED)
def register(
    payload: RegisterIn,
    db: Session = Depends(get_db),
):
    """
    Register a new user.
    
    Returns:
        - user_id: UUID of created user
        - email: User email
        - access_token: JWT access token
        - token_expires_in: Token expiry in seconds
    """
    try:
        user = AuthService.register(
            db=db,
            email=payload.email,
            password=payload.credential,
            display_name=payload.display_name,
        )
    except ValueError as e:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT if "already registered" in str(e) else status.HTTP_400_BAD_REQUEST,
            detail=str(e),
        )
    
    # Generate token
    user, token, expires_in = AuthService.login(db, payload.email, payload.credential)
    
    return {
        "user_id": str(user.id),
        "email": user.email,
        "access_token": token,
        "token_expires_in": expires_in,
    }


@router.post("/login", response_model=dict)
def login(
    payload: LoginIn,
    db: Session = Depends(get_db),
):
    """
    Login user and return JWT token.
    
    Returns:
        - user_id: UUID of user
        - email: User email
        - access_token: JWT access token
        - token_expires_in: Token expiry in seconds
    """
    try:
        user, token, expires_in = AuthService.login(db, payload.email, payload.credential)
    except ValueError as e:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid email or password",
        )
    
    return {
        "user_id": str(user.id),
        "email": user.email,
        "access_token": token,
        "token_expires_in": expires_in,
    }


@router.post("/refresh", response_model=TokenOut)
def refresh(
    refresh_token: str,
    db: Session = Depends(get_db),
):
    """
    Refresh JWT token (optional for MVP, users re-login after expiry).
    """
    raise HTTPException(
        status_code=status.HTTP_501_NOT_IMPLEMENTED,
        detail="Token refresh not implemented for MVP; re-login after expiry",
    )
