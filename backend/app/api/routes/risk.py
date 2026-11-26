from fastapi import APIRouter, HTTPException

from app.api.deps import DB, CurrentUser, get_owned_farm
from app.db.models import RiskPrediction, utcnow
from app.schemas import AdvisoryIn, AdvisoryOut, DiseaseRiskOut, RiskPredictIn, RiskPredictOut
from app.services import risk_rules
from app.services.alerts import maybe_create_risk_alert
from app.services.catalog import load_label_map
from app.services.decision import decide, diagnosis_state
from app.services.weather import SOURCE_LABELS, WeatherUnavailable, get_weather

router = APIRouter(tags=["risk"])


@router.post("/risk/predict", response_model=RiskPredictOut)
def predict(body: RiskPredictIn, user: CurrentUser, db: DB) -> RiskPredictOut:
    farm = get_owned_farm(db, user, body.farm_id)
    if load_label_map(body.crop_code) is None or body.crop_code not in risk_rules.RULE_SETS:
        raise HTTPException(status_code=422, detail="Unsupported crop_code for risk prediction")
    now = utcnow()
    base = dict(
        farm_id=farm.id, crop_code=body.crop_code, horizon_days=body.horizon_days,
        method=risk_rules.METHOD, model_version=risk_rules.RULES_VERSION, generated_at=now,
        disclaimer=risk_rules.DISCLAIMER, score=None,
    )

    def unavailable(source: str, is_demo: bool, stale: bool) -> RiskPredictOut:
        return RiskPredictOut(
            **base, status="unavailable", risk_level="unavailable", target_disease=None, diseases=[],
            weather_source=source, weather_is_demo=is_demo, weather_stale=stale,
        )

    try:
        weather = get_weather(db, farm)
    except WeatherUnavailable as exc:
        return unavailable(SOURCE_LABELS.get(str(exc), str(exc)), False, True)

    try:
        diseases = risk_rules.evaluate(body.crop_code, weather.hourly, body.horizon_days, now)
    except risk_rules.InsufficientWeather:
        # Stale cache may not cover the horizon: say so instead of guessing.
        return unavailable(weather.source_label, weather.is_demo, weather.stale)

    top = max(diseases, key=lambda d: risk_rules.LEVEL_ORDER[d["risk_level"]])
    for d in diseases:
        db.add(
            RiskPrediction(
                farm_id=farm.id, crop_code=body.crop_code, disease_code=d["disease_code"], score=None,
                level=d["risk_level"], horizon_days=body.horizon_days, model_version=risk_rules.RULES_VERSION,
                method=risk_rules.METHOD, drivers=d["drivers"], weather_source=weather.provider, generated_at=now,
            )
        )
    db.commit()

    # Alerts are only raised from live, non-stale data, never from demo weather.
    if not weather.stale and not weather.is_demo:
        for d in diseases:
            maybe_create_risk_alert(db, user, farm, d["disease_code"], d["risk_level"], body.horizon_days, now)

    return RiskPredictOut(
        **base,
        status="ok",
        risk_level=top["risk_level"],
        target_disease=top["disease_code"],
        diseases=[DiseaseRiskOut(**d) for d in diseases],
        weather_source=weather.source_label,
        weather_is_demo=weather.is_demo,
        weather_stale=weather.stale,
    )


@router.post("/advisory", response_model=AdvisoryOut)
def advisory(body: AdvisoryIn, _: CurrentUser) -> AdvisoryOut:
    """Server-side evaluation of the same decision table the app uses offline."""
    d_state = diagnosis_state(body.crop_code, body.predicted_class, body.abstained)
    rule = decide(d_state, body.risk_level)
    return AdvisoryOut(
        diagnosis_state=d_state, risk_state=body.risk_level, advisory_key=rule["advisory_key"],
        priority=rule["priority"], shows_diagnosis=rule["shows_diagnosis"], actions=rule["actions"],
        decision_rules_version=rule["decision_rules_version"],
    )
