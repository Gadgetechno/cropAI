from datetime import datetime, timedelta, timezone
from itertools import product

import pytest

from app.core.security import decrypt_coordinates, encrypt_coordinates, hash_password, verify_password
from app.db.models import Farm, User
from app.services import risk_rules
from app.services.alerts import maybe_create_risk_alert
from app.services.catalog import load_decision_rules, load_label_map
from app.services.decision import decide, diagnosis_state

NOW = datetime(2026, 11, 25, 6, 30, tzinfo=timezone.utc)


def _hours(temp, rh, days=7, start=NOW):
    base = start.replace(minute=0)
    return [{"time": (base + timedelta(hours=i)).isoformat(), "temperature": temp, "humidity": rh,
             "precipitation": 0.0} for i in range(days * 24)]


def test_password_hashing():
    stored = hash_password("s3cure-enough")
    assert verify_password("s3cure-enough", stored)
    assert not verify_password("wrong", stored)
    assert not verify_password("x", "malformed")


def test_coordinate_encryption_roundtrip():
    token = encrypt_coordinates(18.520430, 73.856743)
    assert "18.52" not in token
    assert decrypt_coordinates(token) == (18.52043, 73.856743)


def test_decision_table_is_complete():
    table = load_decision_rules()
    pairs = {(r["diagnosis"], r["risk"]) for r in table["rules"]}
    assert pairs == set(product(table["diagnosis_states"], table["risk_states"]))
    assert len(table["rules"]) == len(pairs)  # no duplicates


@pytest.mark.parametrize("diag,risk", list(product(["none", "healthy", "disease", "uncertain"],
                                                     ["unavailable", "low", "moderate", "high"])))
def test_every_state_combination(diag, risk):
    rule = decide(diag, risk)
    assert rule["actions"]
    if diag == "uncertain":
        assert rule["shows_diagnosis"] is False and "retake_photo" in rule["actions"]
    if diag == "disease":
        assert "consult_extension_officer" in rule["actions"]


def test_diagnosis_state_mapping():
    assert diagnosis_state("tomato", None, None) == "none"
    assert diagnosis_state("tomato", "tomato_healthy", False) == "healthy"
    assert diagnosis_state("tomato", "tomato_leaf_mold", False) == "disease"
    assert diagnosis_state("tomato", "tomato_leaf_mold", True) == "uncertain"
    assert diagnosis_state("tomato", "made_up", False) == "uncertain"


def test_label_map_integrity():
    lm = load_label_map("tomato")
    assert [c["index"] for c in lm["classes"]] == list(range(len(lm["classes"])))
    assert len({c["code"] for c in lm["classes"]}) == len(lm["classes"])
    assert load_label_map("../etc") is None


def test_risk_rules_levels():
    dry = risk_rules.evaluate("tomato", _hours(22, 50), 5, NOW)
    assert {d["risk_level"] for d in dry} == {"low"}
    wet_cool = {d["disease_code"]: d["risk_level"] for d in risk_rules.evaluate("tomato", _hours(18, 95), 5, NOW)}
    assert wet_cool["tomato_late_blight"] == "high"
    assert wet_cool["tomato_early_blight"] == "low"  # 18 C is below the early blight band


def test_risk_rules_ignore_past_hours_and_require_coverage():
    past_wet = _hours(18, 95, days=2, start=NOW - timedelta(days=2))
    future_dry = _hours(18, 40, days=6)
    res = risk_rules.evaluate("tomato", past_wet + future_dry, 5, NOW)
    assert all(d["risk_level"] == "low" for d in res)  # past observations do not leak into the forecast
    with pytest.raises(risk_rules.InsufficientWeather):
        risk_rules.evaluate("tomato", _hours(18, 95, days=2), 5, NOW)


def test_single_window_moderate():
    hours = _hours(22, 50, days=3)
    for h in hours[24:48]:
        h["humidity"] = 95  # one favourable window only
    levels = {d["disease_code"]: d["risk_level"] for d in risk_rules.evaluate("tomato", hours, 3, NOW)}
    assert levels["tomato_late_blight"] == "moderate"


def test_alert_preferences_and_dedup(client, db):
    user = User(auth_uid="t:1", display_name="A", min_alert_severity="high")
    db.add(user)
    db.commit()
    farm = Farm(user_id=user.id, name="f", coarse_latitude=1.0, coarse_longitude=1.0, timezone="Asia/Kolkata")
    db.add(farm)
    db.commit()
    assert maybe_create_risk_alert(db, user, farm, "tomato_late_blight", "moderate", 5, NOW) is None  # below pref
    first = maybe_create_risk_alert(db, user, farm, "tomato_late_blight", "high", 5, NOW)
    again = maybe_create_risk_alert(db, user, farm, "tomato_late_blight", "high", 5, NOW + timedelta(hours=1))
    next_day = maybe_create_risk_alert(db, user, farm, "tomato_late_blight", "high", 5, NOW + timedelta(days=1))
    assert first is not None and again is None and next_day is not None
    assert maybe_create_risk_alert(db, user, farm, "tomato_late_blight", "low", 5, NOW) is None
