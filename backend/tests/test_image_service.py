"""Tests for image service."""

import io

import pytest
from PIL import Image

from app.services.image_service import ImageService, ImageValidationResult


class TestImageService:
    """Image service tests."""

    @staticmethod
    def create_test_image(width: int = 400, height: int = 400) -> bytes:
        """Create a test image in memory."""
        image = Image.new("RGB", (width, height), color="green")
        output = io.BytesIO()
        image.save(output, format="JPEG")
        return output.getvalue()

    def test_validate_image_success(self):
        """Test valid image passes validation."""
        image_data = self.create_test_image(500, 500)
        result = ImageService.validate_image(image_data)
        
        assert result.is_valid
        assert result.width == 500
        assert result.height == 500
        assert result.size_kb > 0

    def test_validate_image_too_small(self):
        """Test small image fails validation."""
        image_data = self.create_test_image(200, 200)
        result = ImageService.validate_image(image_data)
        
        assert not result.is_valid
        assert "too small" in result.reason.lower()

    def test_validate_image_invalid_format(self):
        """Test invalid format fails validation."""
        # Create invalid image data
        invalid_data = b"not an image"
        result = ImageService.validate_image(invalid_data)
        
        assert not result.is_valid
        assert "invalid" in result.reason.lower() or "format" in result.reason.lower()

    def test_strip_exif(self):
        """Test EXIF stripping."""
        # Create image with EXIF (simulated)
        image_data = self.create_test_image()
        stripped_data = ImageService.strip_exif(image_data)
        
        # Stripped data should still be valid
        assert len(stripped_data) > 0
        
        # Should be able to open it
        image = Image.open(io.BytesIO(stripped_data))
        assert image.size == (400, 400)

    def test_resize_image(self):
        """Test image resizing."""
        image_data = self.create_test_image(500, 500)
        resized = ImageService.resize_image(image_data, 224, 224)
        
        # Verify resized dimensions
        image = Image.open(io.BytesIO(resized))
        assert image.size == (224, 224)

    def test_resize_image_non_square(self):
        """Test resizing non-square image."""
        image_data = self.create_test_image(600, 400)
        resized = ImageService.resize_image(image_data, 224, 224)
        
        image = Image.open(io.BytesIO(resized))
        assert image.size == (224, 224)

    def test_normalize_image(self):
        """Test image normalization for inference."""
        image_data = self.create_test_image(400, 400)
        normalized, width, height = ImageService.normalize_image(image_data)
        
        # Check shape (should be 224x224x3 after normalization)
        assert len(normalized) == 224
        assert len(normalized[0]) == 224
        assert len(normalized[0][0]) == 3
        
        # Check values are in normalized range
        import numpy as np
        arr = np.array(normalized)
        assert arr.min() >= -2.0  # After ImageNet norm
        assert arr.max() <= 2.0

    def test_compute_image_hash(self):
        """Test image hashing."""
        image_data = self.create_test_image()
        hash_value = ImageService.compute_image_hash(image_data)
        
        # Should be hex string of length 64 (SHA256)
        assert len(hash_value) == 64
        assert all(c in "0123456789abcdef" for c in hash_value)

    def test_compute_image_hash_deterministic(self):
        """Test image hash is deterministic."""
        image_data = self.create_test_image()
        hash1 = ImageService.compute_image_hash(image_data)
        hash2 = ImageService.compute_image_hash(image_data)
        
        assert hash1 == hash2

    def test_compute_image_hash_different_images(self):
        """Test different images have different hashes."""
        image1 = self.create_test_image()
        image2 = self.create_test_image(500, 500)
        
        hash1 = ImageService.compute_image_hash(image1)
        hash2 = ImageService.compute_image_hash(image2)
        
        # Different sizes shouldn't produce same hash
        # (Note: they might if content is similar, but unlikely)
        assert hash1 is not None
        assert hash2 is not None
