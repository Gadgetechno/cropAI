import os

# Must be set before the app (and its engine/settings) is imported.
os.environ["CROPCARE_ENV"] = "test"
os.environ["CROPCARE_DATABASE_URL"] = "sqlite://"
os.environ["CROPCARE_WEATHER_PROVIDER"] = "demo"
os.environ["CROPCARE_AUTO_CREATE_TABLES"] = "true"

import uuid  # noqa: E402

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402

from app.db.models import Base  # noqa: E402
from app.db.session import SessionLocal, engine  # noqa: E402
from app.main import app  # noqa: E402
from app.services.catalog import seed_crops  # noqa: E402


@pytest.fixture()
def client():
    Base.metadata.drop_all(engine)
    Base.metadata.create_all(engine)
    with SessionLocal() as db:
        seed_crops(db)
    with TestClient(app) as c:
        yield c


@pytest.fixture()
def db():
    with SessionLocal() as session:
        yield session


def register(client, email: str | None = None) -> dict:
    email = email or f"user-{uuid.uuid4().hex[:8]}@example.com"
    body = {"email": email, "password": "correct-horse-battery", "display_name": "Test Farmer"}
    r = client.post("/api/v1/auth/register", json=body)
    assert r.status_code == 201, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def make_farm(client, headers) -> str:
    r = client.post(
        "/api/v1/farms",
        json={"name": "North plot", "latitude": 18.520430, "longitude": 73.856743, "timezone": "Asia/Kolkata"},
        headers=headers,
    )
    assert r.status_code == 201, r.text
    return r.json()["id"]
