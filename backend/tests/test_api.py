import uuid
from datetime import datetime, timedelta, timezone

from tests.conftest import make_farm, register


def _diag(**kw):
    base = {
        "client_id": uuid.uuid4().hex,
        "crop_code": "tomato",
        "predicted_class": "tomato_early_blight",
        "confidence": 0.91,
        "abstained": False,
        "model_version": "tomato-mnv3l-test",
        "captured_at": datetime.now(timezone.utc).isoformat(),
    }
    base.update(kw)
    return base


def test_auth_flow(client):
    h = register(client, "farmer@example.com")
    assert client.get("/api/v1/me", headers=h).json()["email"] == "farmer@example.com"
    assert client.post("/api/v1/auth/register", json={
        "email": "FARMER@example.com", "password": "another-long-one", "display_name": "x"}).status_code == 409
    assert client.post("/api/v1/auth/login", json={"email": "farmer@example.com", "password": "wrong-one"}).status_code == 401
    ok = client.post("/api/v1/auth/login", json={"email": "farmer@example.com", "password": "correct-horse-battery"})
    assert ok.status_code == 200 and ok.json()["token_type"] == "bearer"
    assert client.get("/api/v1/me").status_code == 401
    assert client.get("/api/v1/me", headers={"Authorization": "Bearer garbage"}).status_code == 401


def test_crops_lists_tomato_classes(client):
    h = register(client)
    crops = client.get("/api/v1/crops", headers=h).json()
    tomato = next(c for c in crops if c["code"] == "tomato")
    assert len(tomato["classes"]) == 10
    assert sum(c["is_healthy"] for c in tomato["classes"]) == 1


def test_farm_hides_precise_coordinates_and_enforces_ownership(client):
    h1, h2 = register(client), register(client)
    farm_id = make_farm(client, h1)
    farm = client.get(f"/api/v1/farms/{farm_id}", headers=h1).json()
    assert farm["coarse_latitude"] == 18.5 and farm["coarse_longitude"] == 73.9
    assert "coordinates_encrypted" not in farm and "latitude" not in farm
    assert client.get(f"/api/v1/farms/{farm_id}", headers=h2).status_code == 404
    assert client.get(f"/api/v1/weather/current?farm_id={farm_id}", headers=h2).status_code == 404
    r = client.post("/api/v1/risk/predict", json={"farm_id": farm_id, "crop_code": "tomato", "horizon_days": 5}, headers=h2)
    assert r.status_code == 404


def test_sync_is_idempotent(client):
    h = register(client)
    item = _diag()
    r1 = client.post("/api/v1/diagnoses/sync", json={"items": [item]}, headers=h).json()
    r2 = client.post("/api/v1/diagnoses/sync", json={"items": [item, item]}, headers=h).json()
    assert r1["results"][0]["status"] == "created"
    assert [x["status"] for x in r2["results"]] == ["duplicate", "duplicate"]
    assert r2["results"][0]["id"] == r1["results"][0]["id"]
    assert len(client.get("/api/v1/diagnoses", headers=h).json()["items"]) == 1


def test_sync_validation_and_abstention(client):
    h = register(client)
    other = register(client)
    foreign_farm = make_farm(client, other)
    items = [
        _diag(predicted_class="tomato_not_a_class"),
        _diag(crop_code="potato"),
        _diag(farm_id=foreign_farm),
        _diag(abstained=True, predicted_class="tomato_late_blight", abstain_reason="low_confidence", confidence=0.4),
    ]
    res = client.post("/api/v1/diagnoses/sync", json={"items": items}, headers=h).json()["results"]
    assert [r["status"] for r in res] == ["rejected", "rejected", "rejected", "created"]
    hist = client.get("/api/v1/diagnoses", headers=h).json()["items"]
    assert hist[0]["abstained"] is True and hist[0]["predicted_class"] is None  # never stored as definitive
    naive = _diag(captured_at="2026-11-01T10:00:00")
    assert client.post("/api/v1/diagnoses/sync", json={"items": [naive]}, headers=h).status_code == 422


def test_history_pagination_and_isolation(client):
    h, h2 = register(client), register(client)
    now = datetime.now(timezone.utc)
    items = [_diag(captured_at=(now - timedelta(minutes=i)).isoformat()) for i in range(5)]
    client.post("/api/v1/diagnoses/sync", json={"items": items}, headers=h)
    p1 = client.get("/api/v1/diagnoses?limit=3", headers=h).json()
    assert len(p1["items"]) == 3 and p1["next_before"]
    p2 = client.get("/api/v1/diagnoses", params={"limit": 3, "before": p1["next_before"]}, headers=h).json()
    assert len(p2["items"]) == 2 and p2["next_before"] is None
    assert client.get("/api/v1/diagnoses", headers=h2).json()["items"] == []


def test_weather_shows_source_timestamp_and_demo_flag(client):
    h = register(client)
    farm_id = make_farm(client, h)
    cur = client.get(f"/api/v1/weather/current?farm_id={farm_id}", headers=h).json()
    assert cur["is_demo"] is True and "DEMO" in cur["source_label"]
    assert cur["fetched_at"] and cur["observed_at"] and cur["stale"] is False
    fc = client.get(f"/api/v1/weather/forecast?farm_id={farm_id}", headers=h).json()
    assert len(fc["days"]) >= 7 and fc["timezone"] == "Asia/Kolkata"


def test_risk_predict_contract(client):
    h = register(client)
    farm_id = make_farm(client, h)
    r = client.post("/api/v1/risk/predict", json={"farm_id": farm_id, "crop_code": "tomato", "horizon_days": 5}, headers=h)
    assert r.status_code == 200, r.text
    body = r.json()
    for key in ("risk_level", "score", "target_disease", "horizon_days", "generated_at", "weather_source", "model_version"):
        assert key in body
    assert body["status"] == "ok" and body["horizon_days"] == 5
    assert body["method"] == "rule_based" and body["score"] is None
    assert body["weather_is_demo"] is True
    assert {d["disease_code"] for d in body["diseases"]} == {"tomato_late_blight", "tomato_early_blight"}
    # Demo weather never raises alerts.
    assert client.get("/api/v1/alerts", headers=h).json() == []
    bad = client.post("/api/v1/risk/predict", json={"farm_id": farm_id, "horizon_days": 30}, headers=h)
    assert bad.status_code == 422


def test_advisory_endpoint(client):
    h = register(client)
    r = client.post("/api/v1/advisory", json={"predicted_class": "tomato_late_blight", "abstained": False,
                                              "risk_level": "high"}, headers=h).json()
    assert r["diagnosis_state"] == "disease" and r["priority"] == 4
    r = client.post("/api/v1/advisory", json={"predicted_class": None, "abstained": True, "risk_level": "high"},
                    headers=h).json()
    assert r["diagnosis_state"] == "uncertain" and r["shows_diagnosis"] is False


def test_devices_upsert_and_delete_me(client):
    h = register(client)
    token = "fcm-token-" + "x" * 30
    d1 = client.post("/api/v1/devices", json={"fcm_token": token}, headers=h).json()
    d2 = client.post("/api/v1/devices", json={"fcm_token": token}, headers=h).json()
    assert d1["id"] == d2["id"] and "fcm_token" not in d1
    assert client.delete("/api/v1/me", headers=h).status_code == 204
    assert client.get("/api/v1/me", headers=h).status_code == 401


def test_rag_assistant_context_and_grounding(client):
    h = register(client)
    # 1. Context-aware diagnosis explanation
    r1 = client.post(
        "/api/v1/assistant/chat",
        json={
            "message": "What disease is affecting my plant?",
            "crop_code": "tomato",
            "predicted_class": "tomato_late_blight",
            "confidence": 0.86,
            "abstained": False,
            "risk_level": "high",
        },
        headers=h,
    )
    assert r1.status_code == 200
    b1 = r1.json()
    assert b1["topic"] == "tomato_late_blight"
    assert "Phytophthora infestans" in b1["reply"]
    assert len(b1["sources"]) >= 2

    # 2. Follow-up question using conversation history
    r2 = client.post(
        "/api/v1/assistant/chat",
        json={
            "message": "How can I prevent it in the future?",
            "crop_code": "tomato",
            "history": [
                {"role": "user", "content": "What disease is affecting my plant?"},
                {"role": "assistant", "content": b1["reply"]},
            ],
        },
        headers=h,
    )
    assert r2.status_code == 200
    assert r2.json()["topic"] == "tomato_late_blight"
    assert "Prevention" in r2.json()["reply"]

    # 3. Abstained / low confidence never forces a disease
    r3 = client.post(
        "/api/v1/assistant/chat",
        json={"message": "What is wrong with my leaf?", "abstained": True, "confidence": 0.35},
        headers=h,
    )
    assert r3.status_code == 200
    assert r3.json()["topic"] == "uncertain_diagnosis"

    # 4. General agricultural question
    r4 = client.post(
        "/api/v1/assistant/chat",
        json={"message": "How does soil pH and NPK affect tomato health?"},
        headers=h,
    )
    assert r4.status_code == 200
    assert r4.json()["topic"] == "soil_nutrition"


def test_crops_also_lists_plantdoc_25_classes(client):
    h = register(client)
    crops = client.get("/api/v1/crops", headers=h).json()
    pd_crop = next(c for c in crops if c["code"] == "plantdoc")
    assert len(pd_crop["classes"]) == 25


def test_google_login_verifies_rs256_id_token(client, monkeypatch):
    from datetime import datetime, timedelta, timezone
    import jwt as pyjwt
    from cryptography.hazmat.primitives.asymmetric import rsa
    from app.core.config import get_settings
    from app.services import google_auth

    # 1. Fails cleanly with 503 when not configured
    monkeypatch.setenv("CROPCARE_GOOGLE_CLIENT_IDS", "")
    get_settings.cache_clear()
    r_unconf = client.post("/api/v1/auth/google", json={"id_token": "x" * 30})
    assert r_unconf.status_code == 503

    priv = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    pub = priv.public_key()
    kid = "test-kid-1"
    monkeypatch.setattr(google_auth, "_get_signing_key", lambda k: pub if k == kid else None)
    monkeypatch.setenv("CROPCARE_GOOGLE_CLIENT_IDS", "web-client-123.apps.googleusercontent.com")
    get_settings.cache_clear()
    try:
        now = datetime.now(timezone.utc)
        tok = pyjwt.encode(
            {
                "iss": "https://accounts.google.com",
                "aud": "web-client-123.apps.googleusercontent.com",
                "sub": "google-sub-999",
                "email": "gfarmer@example.com",
                "email_verified": True,
                "name": "Google Farmer",
                "iat": int(now.timestamp()),
                "exp": int((now + timedelta(minutes=10)).timestamp()),
            },
            priv,
            algorithm="RS256",
            headers={"kid": kid},
        )
        r_ok = client.post("/api/v1/auth/google", json={"id_token": tok})
        assert r_ok.status_code == 200, r_ok.text
        bearer = {"Authorization": f"Bearer {r_ok.json()['access_token']}"}
        me = client.get("/api/v1/me", headers=bearer).json()
        assert me["email"] == "gfarmer@example.com"
        assert me["display_name"] == "Google Farmer"

        # Password login against a Google-only account returns 401 without crashing
        r_pw = client.post("/api/v1/auth/login", json={"email": "gfarmer@example.com", "password": "anything"})
        assert r_pw.status_code == 401

        # Wrong audience fails with 401
        bad_aud = pyjwt.encode(
            {
                "iss": "https://accounts.google.com",
                "aud": "wrong-client-id",
                "sub": "google-sub-999",
                "exp": int((now + timedelta(minutes=10)).timestamp()),
            },
            priv,
            algorithm="RS256",
            headers={"kid": kid},
        )
        assert client.post("/api/v1/auth/google", json={"id_token": bad_aud}).status_code == 401
    finally:
        get_settings.cache_clear()


def test_supabase_login_verifies_user_token(client, monkeypatch):
    from app.core.config import get_settings
    from app.services import supabase_auth

    monkeypatch.setenv("CROPCARE_SUPABASE_URL", "")
    monkeypatch.setenv("CROPCARE_SUPABASE_PUBLISHABLE_KEY", "")
    get_settings.cache_clear()
    assert client.post("/api/v1/auth/supabase", json={"access_token": "x" * 30}).status_code == 503

    monkeypatch.setenv("CROPCARE_SUPABASE_URL", "https://example.supabase.co")
    monkeypatch.setenv("CROPCARE_SUPABASE_PUBLISHABLE_KEY", "sb_publishable_test")
    get_settings.cache_clear()

    def _fake_verify(access_token: str, url: str, key: str) -> dict:
        if access_token == "valid-supabase-token-123456":
            return {"sub": "sb-user-1", "email": "sbfarmer@example.com", "name": "Supa Farmer"}
        raise ValueError("Invalid or expired Supabase session")

    monkeypatch.setattr(
        "app.api.routes.auth.verify_supabase_access_token",
        _fake_verify,
    )
    try:
        r_bad = client.post("/api/v1/auth/supabase", json={"access_token": "bad-supabase-token-1234567"})
        assert r_bad.status_code == 401

        r_ok = client.post("/api/v1/auth/supabase", json={"access_token": "valid-supabase-token-123456"})
        assert r_ok.status_code == 200, r_ok.text
        bearer = {"Authorization": f"Bearer {r_ok.json()['access_token']}"}
        me = client.get("/api/v1/me", headers=bearer).json()
        assert me["email"] == "sbfarmer@example.com"
        assert me["display_name"] == "Supa Farmer"
    finally:
        get_settings.cache_clear()
        _ = supabase_auth
