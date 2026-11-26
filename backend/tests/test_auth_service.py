"""Tests for authentication service."""

import pytest
from sqlalchemy.orm import Session

from app.db.models import User
from app.services.auth_service import AuthService


class TestAuthService:
    """Authentication service tests."""

    def test_register_success(self, db: Session):
        """Test successful user registration."""
        email = "test@example.com"
        password = "TestPassword123!"
        display_name = "Test User"
        
        user = AuthService.register(db, email, password, display_name)
        
        assert user.email == email
        assert user.display_name == display_name
        assert user.password_hash is not None
        assert user.id is not None

    def test_register_duplicate_email(self, db: Session):
        """Test registration fails with duplicate email."""
        email = "test@example.com"
        password = "TestPassword123!"
        
        # First registration should succeed
        AuthService.register(db, email, password)
        
        # Second registration should fail
        with pytest.raises(ValueError, match="already registered"):
            AuthService.register(db, email, password)

    def test_register_weak_password(self, db: Session):
        """Test registration fails with weak password."""
        email = "test@example.com"
        password = "short"
        
        with pytest.raises(ValueError, match="at least 8 characters"):
            AuthService.register(db, email, password)

    def test_login_success(self, db: Session):
        """Test successful login."""
        email = "test@example.com"
        password = "TestPassword123!"
        
        # Register user first
        AuthService.register(db, email, password)
        
        # Login
        user, token, expires_in = AuthService.login(db, email, password)
        
        assert user.email == email
        assert token is not None
        assert expires_in > 0

    def test_login_invalid_email(self, db: Session):
        """Test login fails with invalid email."""
        with pytest.raises(ValueError, match="Invalid email or password"):
            AuthService.login(db, "nonexistent@example.com", "password")

    def test_login_wrong_password(self, db: Session):
        """Test login fails with wrong password."""
        email = "test@example.com"
        password = "TestPassword123!"
        
        # Register user
        AuthService.register(db, email, password)
        
        # Login with wrong password
        with pytest.raises(ValueError, match="Invalid email or password"):
            AuthService.login(db, email, "WrongPassword123!")

    def test_verify_token_success(self, db: Session):
        """Test token verification succeeds."""
        email = "test@example.com"
        password = "TestPassword123!"
        
        # Register and login
        AuthService.register(db, email, password)
        user, token, _ = AuthService.login(db, email, password)
        
        # Verify token
        verified_user = AuthService.verify_token(db, token)
        
        assert verified_user is not None
        assert verified_user.id == user.id
        assert verified_user.email == email

    def test_verify_token_invalid(self, db: Session):
        """Test token verification fails with invalid token."""
        verified_user = AuthService.verify_token(db, "invalid.token.here")
        assert verified_user is None

    def test_logout_success(self, db: Session):
        """Test logout invalidates token."""
        email = "test@example.com"
        password = "TestPassword123!"
        
        # Register, login, and logout
        AuthService.register(db, email, password)
        _, token, _ = AuthService.login(db, email, password)
        
        success = AuthService.logout(db, token)
        assert success is True
        
        # Token should no longer verify
        verified_user = AuthService.verify_token(db, token)
        assert verified_user is None

    def test_logout_nonexistent_token(self, db: Session):
        """Test logout fails gracefully with nonexistent token."""
        success = AuthService.logout(db, "invalid.token.here")
        assert success is False
