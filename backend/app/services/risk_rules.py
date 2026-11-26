"""Expert-informed RULE BASELINE for weather-driven disease risk.

This is deliberately *not* called a trained ML predictor: no labelled outbreak records are linked to
weather yet (see docs/risk_model.md). Thresholds are literature-informed starting points and MUST be
validated with local agronomists before reporting.

Horizon semantics: `horizon_days=N` means N consecutive rolling 24-hour windows starting at the hour of
the request. Only current/forecast hours inside that window are used.
"""

from dataclasses import asdict, dataclass
from datetime import datetime, timedelta

RULES_VERSION = "tomato-risk-rules-0.1.0"
METHOD = "rule_based"
DISCLAIMER = (
    "Rule-based estimate from forecast weather, not a trained ML prediction. "
    "Thresholds are provisional and must be validated with local agronomists."
)
LEVEL_ORDER = {"low": 0, "moderate": 1, "high": 2}
MIN_HOURS_PER_WINDOW = 20


class InsufficientWeather(Exception):
    pass


@dataclass(frozen=True)
class DiseaseRule:
    disease_code: str
    t_min: float  # deg C, inclusive
    t_max: float
    rh_min: float  # % relative humidity used as a leaf-wetness proxy
    rain_mm: float  # hourly rain that also counts as a wet hour
    min_hours: int  # favourable hours needed for a "favourable day"


RULE_SETS: dict[str, tuple[DiseaseRule, ...]] = {
    "tomato": (
        # Late blight (Phytophthora infestans): cool, very humid/wet conditions.
        DiseaseRule("tomato_late_blight", 10.0, 25.0, 90.0, 0.2, 10),
        # Early blight (Alternaria spp.): warm with extended leaf wetness.
        DiseaseRule("tomato_early_blight", 20.0, 30.0, 90.0, 0.2, 8),
    )
}


def _favourable(hour: dict, rule: DiseaseRule) -> bool:
    t, rh, rain = hour.get("temperature"), hour.get("humidity"), hour.get("precipitation") or 0.0
    if t is None or not (rule.t_min <= t <= rule.t_max):
        return False
    return (rh is not None and rh >= rule.rh_min) or rain >= rule.rain_mm


def _longest_run(flags: list[bool]) -> int:
    best = cur = 0
    for f in flags:
        cur = cur + 1 if f else 0
        best = max(best, cur)
    return best


def windows(hourly: list[dict], horizon_days: int, now: datetime) -> list[list[dict]]:
    start = now.replace(minute=0, second=0, microsecond=0)
    out: list[list[dict]] = [[] for _ in range(horizon_days)]
    for h in hourly:
        t = datetime.fromisoformat(h["time"])
        idx = int((t - start).total_seconds() // 3600) // 24
        if t >= start and 0 <= idx < horizon_days:
            out[idx].append(h)
    return out


def evaluate(crop_code: str, hourly: list[dict], horizon_days: int, now: datetime) -> list[dict]:
    rules = RULE_SETS.get(crop_code)
    if rules is None:
        raise KeyError(crop_code)
    wins = windows(hourly, horizon_days, now)
    short = [i + 1 for i, w in enumerate(wins) if len(w) < MIN_HOURS_PER_WINDOW]
    if short:
        raise InsufficientWeather(f"forecast windows {short} have fewer than {MIN_HOURS_PER_WINDOW} hours")

    results = []
    for rule in rules:
        counts = [sum(_favourable(h, rule) for h in w) for w in wins]
        fav = [c >= rule.min_hours for c in counts]
        total, run = sum(fav), _longest_run(fav)
        if run >= 2 or total >= 3:
            level = "high"
        elif total >= 1:
            level = "moderate"
        else:
            level = "low"
        results.append(
            {
                "disease_code": rule.disease_code,
                "risk_level": level,
                "score": None,  # rule baseline: no calibrated probability, so no score is reported
                "drivers": {
                    "favourable_days": total,
                    "longest_favourable_run": run,
                    "favourable_hours_per_window": counts,
                    "thresholds": asdict(rule),
                },
            }
        )
    return results
