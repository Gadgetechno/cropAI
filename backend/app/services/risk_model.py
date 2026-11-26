"""Rule-based disease risk calculation model."""

import logging
from typing import NamedTuple

logger = logging.getLogger(__name__)


class RiskAssessment(NamedTuple):
    """Disease risk assessment."""

    risk_level: str  # low, moderate, high
    score: float  # 0-100
    affected_diseases: list[str]
    risk_reason: str


class DiseaseRiskModel:
    """Rule-based model for disease risk prediction based on weather."""

    # Risk rules per disease and crop
    # Format: {crop_type: {disease_class: {rule}}}
    RISK_RULES = {
        "tomato": {
            "Early_Blight": {
                # Moderate risk: 15°C < T < 25°C, RH > 60%, rainfall > 2mm
                # High risk: 20°C < T < 25°C, RH > 80%, rainfall > 2mm
                "low": {
                    "temp_min": 0,
                    "temp_max": 15,
                    "humidity_min": 0,
                    "rainfall_min": 0,
                },
                "moderate": {
                    "temp_min": 15,
                    "temp_max": 25,
                    "humidity_min": 60,
                    "rainfall_min": 2,
                },
                "high": {
                    "temp_min": 15,
                    "temp_max": 30,
                    "humidity_min": 80,
                    "rainfall_min": 2,
                },
            },
            "Late_Blight": {
                # Similar to Early Blight but stricter
                "low": {
                    "temp_min": 0,
                    "temp_max": 10,
                    "humidity_min": 0,
                    "rainfall_min": 0,
                },
                "moderate": {
                    "temp_min": 10,
                    "temp_max": 20,
                    "humidity_min": 70,
                    "rainfall_min": 3,
                },
                "high": {
                    "temp_min": 15,
                    "temp_max": 25,
                    "humidity_min": 85,
                    "rainfall_min": 5,
                },
            },
            "Powdery_Mildew": {
                # Warm, moderate humidity, low rainfall
                "low": {
                    "temp_min": 0,
                    "temp_max": 15,
                    "humidity_min": 0,
                    "rainfall_min": 0,
                },
                "moderate": {
                    "temp_min": 20,
                    "temp_max": 30,
                    "humidity_min": 40,
                    "rainfall_min": 0,
                },
                "high": {
                    "temp_min": 20,
                    "temp_max": 35,
                    "humidity_min": 60,
                    "rainfall_min": 0,
                },
            },
            "Healthy": {
                # Almost never at risk
                "low": {
                    "temp_min": -50,
                    "temp_max": 100,
                    "humidity_min": 0,
                    "rainfall_min": 0,
                },
                "moderate": {
                    "temp_min": 999,
                    "temp_max": -999,
                },
                "high": {
                    "temp_min": 999,
                    "temp_max": -999,
                },
            },
        }
    }

    @staticmethod
    def assess_daily_risk(
        temperature_high: float,
        temperature_low: float,
        humidity: float,
        rainfall_mm: float,
        crop_type: str = "tomato",
    ) -> RiskAssessment:
        """
        Assess disease risk for a single day based on weather.
        
        Args:
            temperature_high: High temperature (°C)
            temperature_low: Low temperature (°C)
            humidity: Relative humidity (0-100%)
            rainfall_mm: Rainfall (mm)
            crop_type: Crop type (default: tomato)
            
        Returns:
            RiskAssessment with risk level, score, and affected diseases
        """
        # Get rules for crop
        crop_rules = DiseaseRiskModel.RISK_RULES.get(crop_type, {})
        
        if not crop_rules:
            logger.warning(f"No risk rules for crop type: {crop_type}")
            return RiskAssessment(
                risk_level="low",
                score=0,
                affected_diseases=[],
                risk_reason="Unknown crop type",
            )

        # Average temperature
        temp_avg = (temperature_high + temperature_low) / 2

        # Assess risk for each disease
        disease_risks = {}
        for disease_class, rule_levels in crop_rules.items():
            risk_level = DiseaseRiskModel._match_rule(
                temp_avg, humidity, rainfall_mm, rule_levels
            )
            if risk_level and risk_level != "low":
                disease_risks[disease_class] = risk_level

        # Determine overall risk level
        if any(r == "high" for r in disease_risks.values()):
            overall_risk = "high"
            affected = [d for d, r in disease_risks.items() if r == "high"]
        elif any(r == "moderate" for r in disease_risks.values()):
            overall_risk = "moderate"
            affected = [d for d, r in disease_risks.items() if r in ["high", "moderate"]]
        else:
            overall_risk = "low"
            affected = []

        # Generate reason
        reason = DiseaseRiskModel._generate_reason(
            temp_avg, humidity, rainfall_mm, overall_risk, affected
        )

        # Calculate score (0-100)
        score = DiseaseRiskModel._calculate_score(temp_avg, humidity, rainfall_mm)

        return RiskAssessment(
            risk_level=overall_risk,
            score=score,
            affected_diseases=affected,
            risk_reason=reason,
        )

    @staticmethod
    def _match_rule(
        temperature: float, humidity: float, rainfall_mm: float, rule_levels: dict
    ) -> str:
        """Match weather conditions to risk level."""
        # Check high risk first
        if DiseaseRiskModel._check_conditions(temperature, humidity, rainfall_mm, rule_levels.get("high", {})):
            return "high"
        
        # Then moderate
        if DiseaseRiskModel._check_conditions(temperature, humidity, rainfall_mm, rule_levels.get("moderate", {})):
            return "moderate"
        
        # Default to low
        return "low"

    @staticmethod
    def _check_conditions(temperature: float, humidity: float, rainfall_mm: float, conditions: dict) -> bool:
        """Check if weather matches conditions."""
        if not conditions:
            return False

        # All conditions must be met
        if "temp_min" in conditions and temperature < conditions["temp_min"]:
            return False
        if "temp_max" in conditions and temperature > conditions["temp_max"]:
            return False
        if "humidity_min" in conditions and humidity < conditions["humidity_min"]:
            return False
        if "rainfall_min" in conditions and rainfall_mm < conditions["rainfall_min"]:
            return False

        return True

    @staticmethod
    def _calculate_score(temperature: float, humidity: float, rainfall_mm: float) -> float:
        """Calculate risk score (0-100)."""
        # Heuristic scoring
        score = 0

        # Temperature score (ideal disease range 15-25°C)
        if 15 <= temperature <= 25:
            score += 30
        elif 10 <= temperature <= 30:
            score += 15

        # Humidity score (high humidity increases risk)
        if humidity > 80:
            score += 40
        elif humidity > 60:
            score += 25
        elif humidity > 40:
            score += 10

        # Rainfall score
        if rainfall_mm > 5:
            score += 30
        elif rainfall_mm > 2:
            score += 20
        elif rainfall_mm > 0:
            score += 5

        return min(100, score)

    @staticmethod
    def _generate_reason(
        temperature: float,
        humidity: float,
        rainfall_mm: float,
        risk_level: str,
        affected_diseases: list,
    ) -> str:
        """Generate human-readable risk reason."""
        factors = []

        if temperature > 20:
            factors.append(f"warm temp ({temperature:.0f}°C)")
        if humidity > 80:
            factors.append(f"high humidity ({humidity:.0f}%)")
        if rainfall_mm > 2:
            factors.append(f"rainfall ({rainfall_mm:.1f}mm)")

        if not factors:
            return "Favorable conditions for disease"

        disease_text = f" for {', '.join(affected_diseases[:2])}" if affected_diseases else ""
        return f"{risk_level.capitalize()} risk due to {' + '.join(factors)}{disease_text}"
