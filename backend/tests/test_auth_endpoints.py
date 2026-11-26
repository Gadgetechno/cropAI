"""Integration tests for authentication endpoints."""

import pytest
from fastapi.testclient import TestClient


class TestAuthEndpoints:
    """Authentication endpoint integration tests."""

    def test_register_endpoint_success(self, client: TestClient):
        """Test POST /api/v1/auth/register succeeds."""
        response = client.post(
            "/api/v1/auth/register",
            json={
                "email": "test@example.com",
                "password": "TestPassword123!",
                "display_name": "Test User",
                "preferred_language": "en",
            },
        )
        
        assert response.status_code == 201
        data = response.json()
        assert "user_id" in data
        assert data["email"] == "test@example.com"
        assert "token" in data
        assert data["token_expires_in"] > 0

    def test_register_endpoint_duplicate_email(self, client: TestClient):
        """Test POST /api/v1/auth/register fails with duplicate email."""
        email = "test@example.com"
        password = "TestPassword123!"
        
        # First registration
        client.post(
            "/api/v1/auth/register",
            json={
                "email": email,
                "password": password,
                "display_name": "Test User",
            },
        )
        
        # Second registration with same email
        response = client.post(
            "/api/v1/auth/register",
            json={
                "email": email,
                "password": password,
                "display_name": "Test User 2",
            },
        )
        
        assert response.status_code == 409

    def test_login_endpoint_success(self, client: TestClient):
        """Test POST /api/v1/auth/login succeeds."""
        email = "test@example.com"
        password = "TestPassword123!"
        
        # Register first
        client.post(
            "/api/v1/auth/register",
            json={
                "email": email,
                "password": password,
                "display_name": "Test User",
            },
        )
        
        # Login
        response = client.post(
            "/api/v1/auth/login",
            json={
                "email": email,
                "password": password,
            },
        )
        
        assert response.status_code == 200
        data = response.json()
        assert "user_id" in data
        assert data["email"] == email
        assert "token" in data
        assert data["token_expires_in"] > 0

    def test_login_endpoint_invalid_credentials(self, client: TestClient):
        """Test POST /api/v1/auth/login fails with invalid credentials."""
        response = client.post(
            "/api/v1/auth/login",
            json={
                "email": "nonexistent@example.com",
                "password": "password",
            },
        )
        
        assert response.status_code == 401

    def test_get_profile_authenticated(self, client: TestClient):
        """Test GET /me returns current user profile."""
        email = "test@example.com"
        password = "TestPassword123!"
        display_name = "Test User"
        
        # Register and login
        client.post(
            "/api/v1/auth/register",
            json={
                "email": email,
                "password": password,
                "display_name": display_name,
            },
        )
        
        login_response = client.post(
            "/api/v1/auth/login",
            json={
                "email": email,
                "password": password,
            },
        )
        
        token = login_response.json()["token"]
        
        # Get profile
        response = client.get(
            "/me",
            headers={"Authorization": f"Bearer {token}"},
        )
        
        assert response.status_code == 200
        data = response.json()
        assert data["email"] == email
        assert data["display_name"] == display_name

    def test_get_profile_unauthenticated(self, client: TestClient):
        """Test GET /me fails without authentication."""
        response = client.get("/me")
        
        assert response.status_code == 403

    def test_update_profile(self, client: TestClient):
        """Test PATCH /me updates user profile."""
        email = "test@example.com"
        password = "TestPassword123!"
        
        # Register and login
        client.post(
            "/api/v1/auth/register",
            json={
                "email": email,
                "password": password,
                "display_name": "Original Name",
            },
        )
        
        login_response = client.post(
            "/api/v1/auth/login",
            json={
                "email": email,
                "password": password,
            },
        )
        
        token = login_response.json()["token"]
        
        # Update profile
        new_display_name = "Updated Name"
        response = client.patch(
            "/me",
            json={"display_name": new_display_name},
            headers={"Authorization": f"Bearer {token}"},
        )
        
        assert response.status_code == 200
        data = response.json()
        assert data["display_name"] == new_display_name
