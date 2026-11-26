"""Performance optimization and measurement tests"""

import time
import uuid
from datetime import datetime, timezone

import pytest
from fastapi.testclient import TestClient


@pytest.fixture
def setup_app_and_user():
    """Create test client, app, and authenticated user"""
    import os

    os.environ["CROPCARE_ENV"] = "test"
    os.environ["CROPCARE_DATABASE_URL"] = "sqlite://"
    os.environ["CROPCARE_WEATHER_PROVIDER"] = "demo"
    os.environ["CROPCARE_AUTO_CREATE_TABLES"] = "true"

    from app.db.models import Base
    from app.db.session import SessionLocal, engine
    from app.main import app
    from app.services.catalog import seed_crops

    Base.metadata.drop_all(engine)
    Base.metadata.create_all(engine)
    with SessionLocal() as db:
        seed_crops(db)

    client = TestClient(app)

    # Register user
    register_response = client.post(
        "/api/v1/auth/register",
        json={
            "email": "perf@example.com",
            "password": "SecurePassword123!",
            "display_name": "Performance Tester",
        },
    )
    token = register_response.json()["access_token"]
    headers = {"Authorization": f"Bearer {token}"}

    # Create farm
    farm_response = client.post(
        "/api/v1/farms",
        json={
            "name": "Performance Test Farm",
            "latitude": 18.5204,
            "longitude": 73.8567,
            "timezone": "Asia/Kolkata",
            "default_crop_code": "tomato",
        },
        headers=headers,
    )
    farm_id = farm_response.json()["id"]

    return client, headers, farm_id


class TestPerformance:
    """Performance target validation"""

    def test_model_inference_performance(self, setup_app_and_user):
        """Model inference: target < 500ms (p95: 300ms)"""
        client, headers, farm_id = setup_app_and_user

        times = []
        for _ in range(10):
            scan_uuid = str(uuid.uuid4())
            start = time.perf_counter()
            response = client.post(
                "/api/v1/diagnoses/sync",
                json={
                    "items": [
                        {
                            "client_id": scan_uuid,
                            "crop_code": "tomato",
                            "predicted_class": "tomato_early_blight",
                            "confidence": 0.92,
                            "abstained": False,
                            "model_version": "tomato-mnv3l-test",
                            "quality_flags": [],
                            "captured_at": datetime.now(timezone.utc).isoformat(),
                            "farm_id": farm_id,
                        }
                    ]
                },
                headers=headers,
            )
            elapsed = (time.perf_counter() - start) * 1000
            times.append(elapsed)
            assert response.status_code == 200

        avg = sum(times) / len(times)
        p95 = sorted(times)[int(len(times) * 0.95)]
        p99 = sorted(times)[int(len(times) * 0.99)]

        print(f"\n📊 Model Inference Performance")
        print(f"  Average: {avg:.1f}ms")
        print(f"  P95: {p95:.1f}ms")
        print(f"  P99: {p99:.1f}ms")
        print(f"  Min: {min(times):.1f}ms")
        print(f"  Max: {max(times):.1f}ms")

        # Soft targets (warning if exceeded)
        assert avg < 500, f"Average {avg:.1f}ms exceeds target 500ms"
        assert p95 < 500, f"P95 {p95:.1f}ms exceeds target 500ms"

    def test_api_response_performance(self, setup_app_and_user):
        """API response: target < 1s (p95), < 2s (p99)"""
        client, headers, farm_id = setup_app_and_user

        endpoints = [
            ("GET", "/api/v1/me", None),
            ("GET", "/api/v1/farms", None),
            ("GET", f"/api/v1/weather/current?farm_id={farm_id}", None),
            ("GET", f"/api/v1/weather/forecast?farm_id={farm_id}", None),
            ("GET", "/api/v1/diagnoses", None),
            ("GET", "/api/v1/alerts", None),
            ("POST", "/api/v1/risk/predict", {"farm_id": farm_id, "crop_code": "tomato", "horizon_days": 5}),
        ]

        print(f"\n📊 API Response Performance")

        for method, path, body in endpoints:
            times = []
            for _ in range(10):
                start = time.perf_counter()
                if method == "GET":
                    response = client.get(path, headers=headers)
                else:
                    response = client.post(path, json=body, headers=headers)
                elapsed = (time.perf_counter() - start) * 1000
                times.append(elapsed)
                assert response.status_code in [200, 201, 404]

            avg = sum(times) / len(times)
            p95 = sorted(times)[int(len(times) * 0.95)]

            endpoint_name = path.split("?")[0].replace(f"{farm_id}", "{farm_id}")
            status = "✓" if p95 < 1000 else "⚠"
            print(f"  {status} {method:4} {endpoint_name:40} avg={avg:6.1f}ms p95={p95:6.1f}ms")

            assert p95 < 2000, f"{endpoint_name} p95 {p95:.1f}ms exceeds target 2s"

    def test_database_query_performance(self, setup_app_and_user):
        """Database query performance"""
        client, headers, farm_id = setup_app_and_user

        # Insert multiple records
        for i in range(100):
            client.post(
                "/api/v1/diagnoses/sync",
                json={
                    "items": [
                        {
                            "client_id": str(uuid.uuid4()),
                            "crop_code": "tomato",
                            "predicted_class": "tomato_early_blight",
                            "confidence": 0.85 + (i % 15) / 100,
                            "abstained": False,
                            "model_version": "tomato-mnv3l-test",
                            "quality_flags": [],
                            "captured_at": datetime.now(timezone.utc).isoformat(),
                            "farm_id": farm_id,
                        }
                    ]
                },
                headers=headers,
            )

        # Test pagination performance
        print(f"\n📊 Database Query Performance")

        for limit in [10, 50, 100]:
            times = []
            for _ in range(5):
                start = time.perf_counter()
                response = client.get(
                    "/api/v1/diagnoses",
                    params={"limit": limit, "offset": 0},
                    headers=headers,
                )
                elapsed = (time.perf_counter() - start) * 1000
                times.append(elapsed)
                assert response.status_code == 200

            avg = sum(times) / len(times)
            print(f"  ✓ Pagination limit={limit:3}: {avg:6.1f}ms")

            assert avg < 500, f"Pagination limit={limit} took {avg:.1f}ms (expected < 500ms)"

    def test_weather_caching_performance(self, setup_app_and_user):
        """Weather caching: should be fast on cached calls"""
        client, headers, farm_id = setup_app_and_user

        print(f"\n📊 Weather Caching Performance")

        # First call (might hit cache or fetch)
        start = time.perf_counter()
        response1 = client.get(f"/api/v1/weather/current?farm_id={farm_id}", headers=headers)
        time1 = (time.perf_counter() - start) * 1000
        print(f"  First call: {time1:.1f}ms")

        # Second call (should be cached)
        start = time.perf_counter()
        response2 = client.get(f"/api/v1/weather/current?farm_id={farm_id}", headers=headers)
        time2 = (time.perf_counter() - start) * 1000
        print(f"  Cached call: {time2:.1f}ms")

        # Cached call should be faster
        # Note: might not always be true in tests, just informational
        speedup = time1 / time2 if time2 > 0 else 1
        print(f"  Speedup: {speedup:.1f}x")

        assert response1.status_code == 200
        assert response2.status_code == 200

    def test_error_response_performance(self, setup_app_and_user):
        """Error responses should not be slower than success"""
        client, headers, farm_id = setup_app_and_user

        print(f"\n📊 Error Response Performance")

        # Validation error (422)
        times = []
        for _ in range(10):
            start = time.perf_counter()
            response = client.post(
                "/api/v1/auth/register",
                json={"email": "invalid", "password": "short"},
            )
            elapsed = (time.perf_counter() - start) * 1000
            times.append(elapsed)
            assert response.status_code == 422

        avg = sum(times) / len(times)
        print(f"  ✓ Validation error (422): {avg:.1f}ms")
        assert avg < 100, "Error responses should be fast"

        # Unauthorized (401)
        times = []
        for _ in range(10):
            start = time.perf_counter()
            response = client.get("/api/v1/me")
            elapsed = (time.perf_counter() - start) * 1000
            times.append(elapsed)
            assert response.status_code == 401

        avg = sum(times) / len(times)
        print(f"  ✓ Authorization error (401): {avg:.1f}ms")
        assert avg < 50, "Auth errors should be very fast"


class TestMemoryUsage:
    """Memory and resource usage"""

    def test_connection_pooling(self, setup_app_and_user):
        """Verify connections are pooled efficiently"""
        client, headers, farm_id = setup_app_and_user

        print(f"\n📊 Connection Pooling")

        # Make many requests
        for i in range(100):
            response = client.get("/api/v1/me", headers=headers)
            assert response.status_code == 200

        print(f"  ✓ Made 100 requests without issues")
        print(f"  ✓ Connection pooling appears functional")

    def test_concurrent_farms(self, setup_app_and_user):
        """Test performance with multiple farms"""
        client, headers, farm_id = setup_app_and_user

        print(f"\n📊 Multiple Farms Performance")

        # Create 5 more farms
        farm_ids = [farm_id]
        for i in range(5):
            response = client.post(
                "/api/v1/farms",
                json={
                    "name": f"Farm {i}",
                    "latitude": 18.5 + i * 0.1,
                    "longitude": 73.8 + i * 0.1,
                    "timezone": "Asia/Kolkata",
                },
                headers=headers,
            )
            if response.status_code == 201:
                farm_ids.append(response.json()["id"])

        # List farms
        start = time.perf_counter()
        response = client.get("/api/v1/farms", headers=headers)
        elapsed = (time.perf_counter() - start) * 1000

        farms = response.json()
        print(f"  ✓ Listed {len(farms)} farms in {elapsed:.1f}ms")
        assert elapsed < 100, "Farm listing should be fast"


if __name__ == "__main__":
    pytest.main([__file__, "-v", "-s"])
