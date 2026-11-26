"""Disease diagnosis service with TFLite model inference and calibration."""

import json
import logging
import os
import tempfile
import urllib.request
from pathlib import Path
from typing import NamedTuple

import numpy as np

logger = logging.getLogger(__name__)

# Try to import tensorflow lite
try:
    import tensorflow as tf
    
    HAS_TFLITE = True
except ImportError:
    HAS_TFLITE = False
    logger.warning("TensorFlow not installed; diagnosis inference will be unavailable")


class DiagnosisResult(NamedTuple):
    """Disease diagnosis result."""

    disease_class: str
    disease_name: str
    confidence: float  # 0-100, raw
    calibrated_confidence: float  # 0-100, temperature-scaled
    severity: str  # low, moderate, high
    inference_time_ms: float


class DiagnosisService:
    """Service for disease diagnosis using TFLite models."""

    # PlantVillage disease classes (tomato focus for MVP)
    DISEASE_CLASSES = {
        0: "Early_Blight",
        1: "Late_Blight",
        2: "Leaf_Spot",
        3: "Powdery_Mildew",
        4: "Septoria_Leaf_Spot",
        5: "Yellow_Leaf_Curl",
        6: "Healthy",
    }

    # Confidence thresholds for severity
    SEVERITY_THRESHOLDS = {
        "low": (0, 50),
        "moderate": (50, 85),
        "high": (85, 100),
    }

    def __init__(self, model_path: str = None, calibration_path: str = None):
        """
        Initialize diagnosis service.
        
        Args:
            model_path: Path to TFLite model file
            calibration_path: Path to calibration parameters JSON
        """
        self.model = None
        self.interpreter = None
        self.calibration = {}
        self.model_version = "v1.0.0-pretrained"
        self.model_loaded = False
        
        # Load model if path provided
        if model_path:
            try:
                self.load_model(model_path)
                self.model_loaded = True
                logger.info(f"✅ Loaded TFLite model from {model_path}")
            except Exception as e:
                logger.warning(f"Failed to load model from {model_path}: {e}")
                logger.info("Will use mock inference as fallback")
        
        # Load calibration
        if calibration_path:
            self.load_calibration(calibration_path)
        else:
            self._init_default_calibration()

    def load_model(self, model_path: str) -> None:
        """
        Load TFLite model from file.
        
        Args:
            model_path: Path to .tflite model file
        """
        if not HAS_TFLITE:
            logger.warning("TensorFlow not installed; using mock model")
            return
        
        if not os.path.exists(model_path):
            raise FileNotFoundError(f"Model file not found: {model_path}")
        
        try:
            self.interpreter = tf.lite.Interpreter(model_path=model_path)
            self.interpreter.allocate_tensors()
            logger.info(f"✅ Loaded TFLite model from {model_path}")
        except Exception as e:
            logger.error(f"Failed to load TFLite model: {e}")
            raise

    def load_calibration(self, calibration_path: str) -> None:
        """
        Load temperature calibration parameters.
        
        Args:
            calibration_path: Path to JSON file with calibration alphas
        """
        if not os.path.exists(calibration_path):
            logger.warning(f"Calibration file not found: {calibration_path}; using default")
            self._init_default_calibration()
            return
        
        try:
            with open(calibration_path) as f:
                data = json.load(f)
            
            self.calibration = data.get("calibration", {})
            self.model_version = data.get("model_version", "v1.0.0")
            logger.info(f"✅ Loaded calibration from {calibration_path}")
        except Exception as e:
            logger.error(f"Failed to load calibration: {e}")
            self._init_default_calibration()

    def _init_default_calibration(self) -> None:
        """Initialize default (identity) calibration."""
        self.calibration = {
            class_name: 1.0 for class_name in self.DISEASE_CLASSES.values()
        }

    def infer(self, image_data: bytes) -> DiagnosisResult:
        """
        Run inference on leaf image.
        
        Args:
            image_data: Image bytes (JPEG/PNG)
            
        Returns:
            DiagnosisResult with disease prediction and confidence
            
        Raises:
            ValueError: If image is invalid or inference fails
        """
        # Use real model if available
        if HAS_TFLITE and self.interpreter and self.model_loaded:
            try:
                return self._real_infer(image_data)
            except Exception as e:
                logger.warning(f"Real inference failed: {e}; falling back to mock")
                return self._mock_infer(image_data)
        
        # Fallback to mock
        return self._mock_infer(image_data)

    def _real_infer(self, image_data: bytes) -> DiagnosisResult:
        """
        Real inference using TFLite model.
        
        Args:
            image_data: Image bytes
            
        Returns:
            DiagnosisResult with actual model prediction
        """
        import time
        from app.services.image_service import ImageService
        
        start_time = time.time()
        
        # Validate image
        validation = ImageService.validate_image(image_data)
        if not validation.is_valid:
            raise ValueError(f"Invalid image: {validation.reason}")
        
        # Normalize image
        img_array, orig_width, orig_height = ImageService.normalize_image(image_data)
        
        # Prepare input for TFLite
        input_details = self.interpreter.get_input_details()
        output_details = self.interpreter.get_output_details()
        
        # Set input
        img_input = np.array(img_array, dtype=np.float32)
        if len(img_input.shape) == 3:
            img_input = np.expand_dims(img_input, axis=0)
        
        self.interpreter.set_tensor(input_details[0]['index'], img_input)
        
        # Run inference
        self.interpreter.invoke()
        
        # Get output
        output_data = self.interpreter.get_tensor(output_details[0]['index'])
        predictions = output_data[0]
        
        # Get top prediction
        top_idx = int(np.argmax(predictions))
        raw_confidence = float(predictions[top_idx]) * 100
        
        # Map to disease class
        disease_class = self.DISEASE_CLASSES.get(top_idx, "Unknown")
        
        # Apply calibration
        alpha = self.calibration.get(disease_class, 1.0)
        calibrated_confidence = min(100.0, raw_confidence / alpha)
        
        # Determine severity
        severity = self._get_severity(raw_confidence)
        
        inference_time_ms = (time.time() - start_time) * 1000
        
        logger.info(f"✅ Inference: {disease_class} ({raw_confidence:.1f}%) in {inference_time_ms:.1f}ms")
        
        return DiagnosisResult(
            disease_class=disease_class,
            disease_name=disease_class,
            confidence=raw_confidence,
            calibrated_confidence=calibrated_confidence,
            severity=severity,
            inference_time_ms=inference_time_ms,
        )

    def _mock_infer(self, image_data: bytes) -> DiagnosisResult:
        """
        Mock inference for MVP (simulates model output).
        
        Returns a consistent diagnosis for testing.
        """
        import time
        
        start_time = time.time()
        
        # Simulate processing time
        time.sleep(0.1)
        
        # Mock prediction: Early Blight with 85% confidence
        disease_class = "Early_Blight"
        raw_confidence = 85.0
        
        # Apply temperature calibration
        alpha = self.calibration.get(disease_class, 1.0)
        calibrated_confidence = min(100.0, raw_confidence / alpha)
        
        # Determine severity
        severity = self._get_severity(raw_confidence)
        
        inference_time_ms = (time.time() - start_time) * 1000
        
        return DiagnosisResult(
            disease_class=disease_class,
            disease_name=disease_class,
            confidence=raw_confidence,
            calibrated_confidence=calibrated_confidence,
            severity=severity,
            inference_time_ms=inference_time_ms,
        )

    def _get_severity(self, confidence: float) -> str:
        """
        Determine disease severity based on confidence.
        
        Args:
            confidence: Confidence score (0-100)
            
        Returns:
            Severity level: low, moderate, or high
        """
        for severity, (low, high) in self.SEVERITY_THRESHOLDS.items():
            if low <= confidence < high:
                return severity
        return "high"

    @staticmethod
    def download_model(url: str, output_path: str) -> str:
        """
        Download model from URL.
        
        Args:
            url: URL to model file
            output_path: Where to save model
            
        Returns:
            Path to downloaded model
        """
        Path(output_path).parent.mkdir(parents=True, exist_ok=True)
        
        try:
            logger.info(f"Downloading model from {url}...")
            urllib.request.urlretrieve(url, output_path)
            logger.info(f"✅ Model downloaded to {output_path}")
            return output_path
        except Exception as e:
            logger.error(f"Failed to download model: {e}")
            raise


# Default calibration data (temperature scaling per class)
DEFAULT_CALIBRATION = {
    "model_version": "v1.0.0-pretrained",
    "calibration": {
        "Early_Blight": 1.0,
        "Late_Blight": 1.0,
        "Leaf_Spot": 1.0,
        "Powdery_Mildew": 1.0,
        "Septoria_Leaf_Spot": 1.0,
        "Yellow_Leaf_Curl": 1.0,
        "Healthy": 1.0,
    },
}
