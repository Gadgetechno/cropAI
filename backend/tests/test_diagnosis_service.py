"""Tests for diagnosis service."""

import pytest

from app.services.diagnosis_service import DiagnosisService, DiagnosisResult


class TestDiagnosisService:
    """Diagnosis service tests."""

    def test_init_default(self):
        """Test service initialization with defaults."""
        service = DiagnosisService()
        
        assert service.model is None
        assert service.calibration is not None
        assert len(service.DISEASE_CLASSES) > 0

    def test_load_calibration_default(self):
        """Test default calibration initialization."""
        service = DiagnosisService()
        
        # Should have calibration for all disease classes
        for disease_name in service.DISEASE_CLASSES.values():
            assert disease_name in service.calibration
            assert service.calibration[disease_name] == 1.0

    def test_mock_inference(self):
        """Test mock inference returns valid result."""
        service = DiagnosisService()
        
        # Mock image data (doesn't matter what it is for mock)
        mock_image = b"fake image data"
        
        result = service.infer(mock_image)
        
        assert isinstance(result, DiagnosisResult)
        assert result.disease_class in service.DISEASE_CLASSES.values()
        assert 0 <= result.confidence <= 100
        assert 0 <= result.calibrated_confidence <= 100
        assert result.severity in ["low", "moderate", "high"]
        assert result.inference_time_ms > 0

    def test_severity_classification_low(self):
        """Test severity classification for low confidence."""
        service = DiagnosisService()
        
        severity = service._get_severity(25)
        assert severity == "low"

    def test_severity_classification_moderate(self):
        """Test severity classification for moderate confidence."""
        service = DiagnosisService()
        
        severity = service._get_severity(70)
        assert severity == "moderate"

    def test_severity_classification_high(self):
        """Test severity classification for high confidence."""
        service = DiagnosisService()
        
        severity = service._get_severity(95)
        assert severity == "high"

    def test_disease_classes_mapping(self):
        """Test disease class indices are properly mapped."""
        service = DiagnosisService()
        
        # Should have mapping for typical plant diseases
        disease_names = set(service.DISEASE_CLASSES.values())
        assert "Healthy" in disease_names
        assert "Early_Blight" in disease_names or len(disease_names) > 0

    def test_calibration_alphas(self):
        """Test calibration alphas are numeric."""
        service = DiagnosisService()
        
        for disease_class, alpha in service.calibration.items():
            assert isinstance(alpha, (int, float))
            assert alpha > 0

    def test_inference_multiple_calls(self):
        """Test multiple inferences produce consistent structure."""
        service = DiagnosisService()
        
        for i in range(3):
            result = service.infer(b"mock image")
            
            assert result.confidence >= 0
            assert result.calibrated_confidence >= 0
            assert result.severity in ["low", "moderate", "high"]
            assert result.inference_time_ms >= 0
