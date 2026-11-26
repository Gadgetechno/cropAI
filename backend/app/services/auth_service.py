"""Authentication service with JWT and password hashing."""

import uuid
from datetime import datetime, timedelta, timezone

from sqlalchemy.orm import Session

from app.core.security import (
    create_access_token,
    decode_access_token,
    hash_password,
    verify_password,
)
from app.db.models import User, AuthToken


class AuthService:
    """Service for user authentication, registration, and token management."""

    @staticmethod
    def register(db: Session, email: str, password: str, display_name: str = None) -> User:
        """
        Register a new user with email and password.
        
        Args:
            db: Database session
            email: User email (must be unique)
            password: Plain text password (will be hashed)
            display_name: Optional user display name
            
        Returns:
            Created User object
            
        Raises:
            ValueError: If email already exists
        """
        # Check if email already exists
        existing_user = db.query(User).filter(User.email == email).first()
        if existing_user:
            raise ValueError(f"Email {email} already registered")
        
        # Validate password
        if len(password) < 8:
            raise ValueError("Password must be at least 8 characters")
        
        # Hash password
        password_hash = hash_password(password)
        
        # Create user
        user = User(
            id=uuid.uuid4(),
            auth_uid=str(uuid.uuid4()),  # Unique internal ID
            email=email,
            password_hash=password_hash,
            display_name=display_name or email.split("@")[0],
        )
        
        db.add(user)
        db.commit()
        db.refresh(user)
        
        return user

    @staticmethod
    def login(db: Session, email: str, password: str) -> tuple[User, str, int]:
        """
        Authenticate user and return JWT token.
        
        Args:
            db: Database session
            email: User email
            password: Plain text password
            
        Returns:
            Tuple of (User, access_token, token_expires_in_seconds)
            
        Raises:
            ValueError: If credentials are invalid
        """
        user = db.query(User).filter(User.email == email).first()
        
        if not user or not verify_password(password, user.password_hash):
            raise ValueError("Invalid email or password")
        
        # Create JWT token
        access_token, expires_in_seconds = create_access_token(user.id)
        
        # Store token in database
        expires_at = datetime.now(timezone.utc) + timedelta(seconds=expires_in_seconds)
        auth_token = AuthToken(
            id=uuid.uuid4(),
            user_id=user.id,
            access_token=access_token,
            refresh_token=None,  # Optional for MVP
            expires_at=expires_at,
        )
        db.add(auth_token)
        db.commit()
        
        return user, access_token, expires_in_seconds

    @staticmethod
    def verify_token(db: Session, token: str) -> User | None:
        """
        Verify JWT token and return associated user.
        
        Args:
            db: Database session
            token: JWT token
            
        Returns:
            User object if token is valid, None otherwise
        """
        # Decode token
        user_id = decode_access_token(token)
        if not user_id:
            return None
        
        # Check if token exists in database and is not expired
        auth_token = db.query(AuthToken).filter(
            AuthToken.access_token == token,
            AuthToken.expires_at > datetime.now(timezone.utc),
        ).first()
        
        if not auth_token:
            return None
        
        # Get user
        user = db.query(User).filter(User.id == user_id).first()
        return user

    @staticmethod
    def logout(db: Session, token: str) -> bool:
        """
        Logout user by invalidating token.
        
        Args:
            db: Database session
            token: JWT token to invalidate
            
        Returns:
            True if logout successful, False otherwise
        """
        auth_token = db.query(AuthToken).filter(AuthToken.access_token == token).first()
        if auth_token:
            db.delete(auth_token)
            db.commit()
            return True
        return False

    @staticmethod
    def refresh_token(db: Session, refresh_token: str) -> tuple[str, int] | None:
        """
        Refresh JWT token using refresh token.
        
        Args:
            db: Database session
            refresh_token: Refresh token
            
        Returns:
            Tuple of (new_access_token, expires_in_seconds) or None if invalid
        """
        # This is optional for MVP - for now, users re-login after expiry
        # Can be implemented later if needed
        return None
