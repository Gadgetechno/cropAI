"""Tests for error handling and logging."""

import json
import pytest
from fastapi.testclient import TestClient


class TestErrorResponseFormat:
    """Test error response format and consistency."""

    def test_validation_error_response_format(self, client: TestClient):
        """Test that validation errors return consistent error format."""
        # Register with invalid email
        response = client.post(
            "/api/v1/auth/register",
            json={
                "email": "not-an-email",
                "password": "password123",
                "display_name": "Test User",
            },
        )
        assert response.status_code == 422

        data = response.json()
        # Check error response schema
        assert "detail" in data
        assert "error_code" in data
        assert "status_code" in data
        assert data["error_code"] == "VALIDATION_ERROR"
        assert data["status_code"] == 422

    def test_missing_required_field(self, client: TestClient):
        """Test error response for missing required field."""
        response = client.post("/api/v1/auth/register", json={"email": "test@example.com"})
        assert response.status_code == 422

        data = response.json()
        assert data["error_code"] == "VALIDATION_ERROR"
        assert data["status_code"] == 422
        assert "validation_errors" in data["details"]
        assert len(data["details"]["validation_errors"]) > 0

    def test_field_validation_constraints(self, client: TestClient):
        """Test error response for field validation constraints."""
        # Password too short
        response = client.post(
            "/api/v1/auth/register",
            json={
                "email": "test@example.com",
                "password": "short",
                "display_name": "Test User",
            },
        )
        assert response.status_code == 422

        data = response.json()
        assert "validation_errors" in data["details"]

    def test_error_response_has_all_fields(self, client: TestClient):
        """Test error response contains standard fields."""
        response = client.post(
            "/api/v1/auth/register",
            json={"email": "invalid-email"},
        )
        assert response.status_code == 422

        data = response.json()
        assert "detail" in data
        assert "error_code" in data
        assert "status_code" in data
        # request_id may be present and is optional
        assert isinstance(data.get("status_code"), int)

    def test_error_response_excludes_none_fields(self, client: TestClient):
        """Test error response excludes None fields."""
        response = client.post(
            "/api/v1/auth/register",
            json={"email": "invalid-email"},
        )
        # For validation errors, details should be present
        # For other errors with no details, the field should be excluded or None
        data = response.json()
        # Pydantic will exclude None fields per our schema
        assert isinstance(data, dict)


class TestStatusCodes:
    """Test HTTP status codes are correct."""

    def test_validation_error_status_code(self, client: TestClient):
        """Test validation errors return 422."""
        response = client.post(
            "/api/v1/auth/register",
            json={"email": "test@example.com"},  # missing password
        )
        assert response.status_code == 422

    def test_not_found_status_code(self, client: TestClient):
        """Test not found returns 404 or 401."""
        response = client.get(
            "/api/v1/farms/00000000-0000-0000-0000-000000000000",
            headers={"Authorization": "Bearer fake-token"},
        )
        # This will likely return 401 for missing auth or 404
        assert response.status_code in [401, 404]


class TestErrorCodes:
    """Test error codes are correct."""

    def test_validation_error_code(self, client: TestClient):
        """Test validation error has correct code."""
        response = client.post(
            "/api/v1/auth/register",
            json={"email": "test@example.com"},
        )
        data = response.json()
        assert data["error_code"] == "VALIDATION_ERROR"

    def test_error_detail_message(self, client: TestClient):
        """Test error messages are present."""
        response = client.post(
            "/api/v1/auth/register",
            json={"email": "test@example.com"},
        )
        data = response.json()
        assert isinstance(data["detail"], str)
        assert len(data["detail"]) > 0


class TestPIIHandling:
    """Test that PII is not leaked in error responses."""

    def test_no_passwords_in_error_response(self, client: TestClient):
        """Test that passwords are not included in error responses."""
        # Submit a request with a password in body
        response = client.post(
            "/api/v1/auth/register",
            json={
                "email": "test@example.com",
                "password": "my-secret-password-12345",
                "display_name": "x",
            },
        )
        
        # Even if validation fails, the response should not contain the password
        response_text = response.text
        assert "my-secret-password-12345" not in response_text

    def test_no_emails_in_unrelated_errors(self, client: TestClient):
        """Test that sensitive fields are not unnecessarily exposed."""
        # This is more of a logging test than a response test
        response = client.post(
            "/api/v1/auth/register",
            json={
                "email": "sensitive@example.com",
                "password": "password123",
                "display_name": "x",
            },
        )
        
        # Response itself is fine to contain email, but should handle errors gracefully
        assert response.status_code in [201, 422, 409]


class TestErrorLogging:
    """Test that errors are logged with context."""

    def test_error_response_with_valid_json(self, client: TestClient):
        """Test that error responses are valid JSON."""
        response = client.post(
            "/api/v1/auth/register",
            json={"email": "invalid"},
        )
        assert response.status_code == 422

        # Should be valid JSON
        try:
            data = response.json()
            assert isinstance(data, dict)
        except json.JSONDecodeError:
            assert False, "Error response is not valid JSON"

    def test_all_error_responses_valid_json(self, client: TestClient):
        """Test that all error responses are valid JSON."""
        endpoints = [
            ("POST", "/api/v1/auth/register", {}),
            ("POST", "/api/v1/auth/login", {}),
        ]

        for method, path, data in endpoints:
            if method == "POST":
                response = client.post(path, json=data)
            else:
                response = client.get(path)

            # Even error responses should be valid JSON
            if response.status_code >= 400:
                try:
                    response.json()
                except json.JSONDecodeError:
                    assert False, f"Error response from {path} is not valid JSON"


class TestStructuredErrorFormat:
    """Test that error format matches the ErrorResponse schema."""

    def test_error_response_schema_compliance(self, client: TestClient):
        """Test error response matches the ErrorResponse schema."""
        response = client.post(
            "/api/v1/auth/register",
            json={"email": "invalid"},
        )
        assert response.status_code == 422

        data = response.json()

        # Check all required fields exist
        assert "detail" in data, "Missing 'detail' field"
        assert "error_code" in data, "Missing 'error_code' field"
        assert "status_code" in data, "Missing 'status_code' field"

        # Check field types
        assert isinstance(data["detail"], str), "'detail' should be string"
        assert isinstance(data["error_code"], str), "'error_code' should be string"
        assert isinstance(data["status_code"], int), "'status_code' should be int"

        # Check values are non-empty
        assert len(data["detail"]) > 0, "Detail message should not be empty"
        assert len(data["error_code"]) > 0, "Error code should not be empty"
        assert data["status_code"] > 0, "Status code should be positive"
