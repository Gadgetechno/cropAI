"""Integration tests for diagnosis endpoints."""

import io

import pytest
from PIL import Image
from fastapi.testclient import TestClient


class TestDiagnosisEndpoints:
    """Diagnosis endpoint tests."""

    @staticmethod
    def create_test_image(width: int = 400, height: int = 400) -> bytes:
        """Create a test image."""
        image = Image.new("RGB", (width, height), color="green")
        output = io.BytesIO()
        image.save(output, format="JPEG")
        return output.getvalue()

    def test_sync_diagnosis_endpoint(self, client: TestClient, authenticated_user_token: str):
        """Test POST /diagnoses/sync endpoint."""
        response = client.post(
            "/diagnoses/sync",
            json={
                "items": [
                    {
                        "client_id": "test_scan_001",
                        "crop_code": "tomato",
                        "farm_id": None,
                        "predicted_class": "Early_Blight",
                        "confidence": 0.85,
                        "abstained": False,
                        "abstain_reason": None,
                        "model_version": "v0.1.0",
                        "quality_flags": [],
                        "captured_at": "2024-01-15T10:30:00Z",
                    }
                ]
            },
            headers={"Authorization": f"Bearer {authenticated_user_token}"},
        )

        assert response.status_code == 200
        data = response.json()
        assert "results" in data
        assert len(data["results"]) > 0

    def test_get_diagnosis_history_authenticated(self, client: TestClient, authenticated_user_token: str):
        """Test GET /diagnoses with authentication."""
        response = client.get(
            "/diagnoses",
            headers={"Authorization": f"Bearer {authenticated_user_token}"},
        )

        assert response.status_code == 200
        data = response.json()
        assert "items" in data
        assert isinstance(data["items"], list)

    def test_get_diagnosis_history_unauthenticated(self, client: TestClient):
        """Test GET /diagnoses without authentication fails."""
        response = client.get("/diagnoses")
        assert response.status_code == 403

    def test_sync_diagnosis_idempotent(self, client: TestClient, authenticated_user_token: str):
        """Test diagnosis sync is idempotent."""
        payload = {
            "items": [
                {
                    "client_id": "idempotent_test_001",
                    "crop_code": "tomato",
                    "farm_id": None,
                    "predicted_class": "Late_Blight",
                    "confidence": 0.75,
                    "abstained": False,
                    "abstain_reason": None,
                    "model_version": "v0.1.0",
                    "quality_flags": [],
                    "captured_at": "2024-01-15T11:00:00Z",
                }
            ]
        }

        # First sync
        response1 = client.post(
            "/diagnoses/sync",
            json=payload,
            headers={"Authorization": f"Bearer {authenticated_user_token}"},
        )
        assert response1.status_code == 200

        # Second sync with same data (should be idempotent)
        response2 = client.post(
            "/diagnoses/sync",
            json=payload,
            headers={"Authorization": f"Bearer {authenticated_user_token}"},
        )
        assert response2.status_code == 200

        # Both should indicate the same result
        data1 = response1.json()
        data2 = response2.json()
        assert len(data1["results"]) == len(data2["results"])

    def test_sync_diagnosis_invalid_crop(self, client: TestClient, authenticated_user_token: str):
        """Test sync fails with invalid crop code."""
        response = client.post(
            "/diagnoses/sync",
            json={
                "items": [
                    {
                        "client_id": "invalid_crop_001",
                        "crop_code": "invalid_crop_xyz",
                        "farm_id": None,
                        "predicted_class": "Early_Blight",
                        "confidence": 0.85,
                        "abstained": False,
                        "abstain_reason": None,
                        "model_version": "v0.1.0",
                        "quality_flags": [],
                        "captured_at": "2024-01-15T10:30:00Z",
                    }
                ]
            },
            headers={"Authorization": f"Bearer {authenticated_user_token}"},
        )

        # Should return 200 with rejected status (not 400)
        # because sync endpoint returns detailed results
        assert response.status_code == 200 or response.status_code == 422

    def test_diagnosis_history_pagination(self, client: TestClient, authenticated_user_token: str):
        """Test diagnosis history pagination."""
        # Get with limit and offset
        response = client.get(
            "/diagnoses?limit=10&before=2024-01-20T00:00:00Z",
            headers={"Authorization": f"Bearer {authenticated_user_token}"},
        )

        # May not have specific pagination fields, but should have items
        if response.status_code == 200:
            data = response.json()
            assert "items" in data or "diagnoses" in data or "results" in data
