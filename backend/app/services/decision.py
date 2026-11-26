"""Transparent decision engine: diagnosis state x weather-risk state -> advisory.

The two signals stay separate; this table only decides which advice and priority to show.
"""

from app.services.catalog import class_info, load_decision_rules


def diagnosis_state(crop_code: str | None, predicted_class: str | None, abstained: bool | None) -> str:
    if predicted_class is None and abstained is None:
        return "none"
    if abstained or predicted_class is None:
        return "uncertain"
    info = class_info(crop_code or "", predicted_class)
    if info is None:
        return "uncertain"  # unknown class -> never give a definitive answer
    return "healthy" if info["is_healthy"] else "disease"


def decide(diag_state: str, risk_state: str) -> dict:
    table = load_decision_rules()
    for rule in table["rules"]:
        if rule["diagnosis"] == diag_state and rule["risk"] == risk_state:
            return {**rule, "decision_rules_version": table["version"]}
    raise KeyError(f"No decision rule for diagnosis={diag_state!r} risk={risk_state!r}")
