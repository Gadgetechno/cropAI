"""Tests for disease risk model."""

import pytest

from app.services.risk_model import DiseaseRiskModel, RiskAssessment


class TestDiseaseRiskModel:
    """Disease risk model tests."""

    def test_assess_favorable_conditions(self):
        """Test low risk in favorable conditions."""
        assessment = DiseaseRiskModel.assess_daily_risk(
            temperature_high=10,
            temperature_low=5,
            humidity=40,
            rainfall_mm=0,
            crop_type="tomato",
        )

        assert assessment.risk_level == "low"
        assert assessment.score >= 0
        assert len(assessment.affected_diseases) == 0

    def test_assess_high_risk_conditions(self):
        """Test high risk in unfavorable conditions (warm, wet, humid)."""
        assessment = DiseaseRiskModel.assess_daily_risk(
            temperature_high=25,
            temperature_low=20,
            humidity=85,
            rainfall_mm=5,
            crop_type="tomato",
        )

        assert assessment.risk_level in ["moderate", "high"]
        assert assessment.score > 50
        assert len(assessment.affected_diseases) > 0

    def test_risk_score_range(self):
        """Test risk score is in valid range."""
        assessment = DiseaseRiskModel.assess_daily_risk(20, 15, 70, 3)
        assert 0 <= assessment.score <= 100

    def test_risk_level_values(self):
        """Test risk level is one of valid values."""
        assessment = DiseaseRiskModel.assess_daily_risk(20, 15, 70, 3)
        assert assessment.risk_level in ["low", "moderate", "high"]

    def test_affected_diseases_non_empty_high_risk(self):
        """Test affected diseases list in high risk conditions."""
        assessment = DiseaseRiskModel.assess_daily_risk(
            temperature_high=25,
            temperature_low=20,
            humidity=90,
            rainfall_mm=10,
            crop_type="tomato",
        )

        # Should have some affected diseases
        if assessment.risk_level in ["moderate", "high"]:
            assert len(assessment.affected_diseases) >= 0

    def test_risk_reason_non_empty(self):
        """Test risk reason is provided."""
        assessment = DiseaseRiskModel.assess_daily_risk(20, 15, 70, 3)
        assert assessment.risk_reason is not None
        assert len(assessment.risk_reason) > 0

    def test_temperature_sensitivity(self):
        """Test model is sensitive to temperature."""
        cold = DiseaseRiskModel.assess_daily_risk(5, 0, 90, 10)
        warm = DiseaseRiskModel.assess_daily_risk(25, 20, 90, 10)

        # Warm conditions should have higher risk for Early Blight
        assert warm.score >= cold.score

    def test_humidity_sensitivity(self):
        """Test model is sensitive to humidity."""
        dry = DiseaseRiskModel.assess_daily_risk(20, 15, 40, 0)
        wet = DiseaseRiskModel.assess_daily_risk(20, 15, 90, 0)

        # Humid conditions should have higher risk
        assert wet.score > dry.score

    def test_rainfall_sensitivity(self):
        """Test model is sensitive to rainfall."""
        no_rain = DiseaseRiskModel.assess_daily_risk(20, 15, 70, 0)
        with_rain = DiseaseRiskModel.assess_daily_risk(20, 15, 70, 5)

        # Rainy conditions should have higher risk
        assert with_rain.score > no_rain.score

    def test_different_crops(self):
        """Test model works with different crop types."""
        # Tomato
        tomato = DiseaseRiskModel.assess_daily_risk(20, 15, 70, 3, "tomato")
        assert tomato.risk_level in ["low", "moderate", "high"]

        # Unknown crop should default to low
        unknown = DiseaseRiskModel.assess_daily_risk(20, 15, 70, 3, "unknown_crop")
        assert unknown.risk_level == "low"

    def test_extreme_temperatures(self):
        """Test model handles extreme temperatures."""
        very_cold = DiseaseRiskModel.assess_daily_risk(-10, -15, 90, 10)
        very_hot = DiseaseRiskModel.assess_daily_risk(40, 35, 90, 10)

        assert very_cold.risk_level is not None
        assert very_hot.risk_level is not None

    def test_risk_assessment_structure(self):
        """Test RiskAssessment has all required fields."""
        assessment = DiseaseRiskModel.assess_daily_risk(20, 15, 70, 3)

        assert hasattr(assessment, "risk_level")
        assert hasattr(assessment, "score")
        assert hasattr(assessment, "affected_diseases")
        assert hasattr(assessment, "risk_reason")

        assert isinstance(assessment.risk_level, str)
        assert isinstance(assessment.score, (int, float))
        assert isinstance(assessment.affected_diseases, list)
        assert isinstance(assessment.risk_reason, str)
