"""Image processing and validation service."""

import io
import logging
from typing import NamedTuple

try:
    from PIL import Image
    import piexif
    HAS_PIL = True
except ImportError:
    HAS_PIL = False

logger = logging.getLogger(__name__)


class ImageValidationResult(NamedTuple):
    """Image validation result."""

    is_valid: bool
    reason: str = None  # Reason if invalid
    width: int = None
    height: int = None
    size_kb: float = None


class ImageService:
    """Service for image processing and validation."""

    # Minimum and maximum image dimensions
    MIN_WIDTH = 224
    MIN_HEIGHT = 224
    MIN_RESOLUTION_PIXELS = 400 * 400
    MAX_FILE_SIZE_MB = 10

    # Supported formats
    SUPPORTED_FORMATS = {"JPEG", "PNG"}

    @staticmethod
    def validate_image(image_data: bytes) -> ImageValidationResult:
        """
        Validate leaf image for quality and format.
        
        Args:
            image_data: Image bytes (JPEG/PNG)
            
        Returns:
            ImageValidationResult with validation status
        """
        if not HAS_PIL:
            logger.warning("Pillow not installed; skipping image validation")
            return ImageValidationResult(is_valid=True, reason="Pillow not installed, skipping validation")

        # Check file size
        size_mb = len(image_data) / (1024 * 1024)
        if size_mb > ImageService.MAX_FILE_SIZE_MB:
            return ImageValidationResult(
                is_valid=False,
                reason=f"File too large: {size_mb:.1f}MB (max {ImageService.MAX_FILE_SIZE_MB}MB)",
            )

        # Try to open image
        try:
            image = Image.open(io.BytesIO(image_data))
        except Exception as e:
            return ImageValidationResult(
                is_valid=False,
                reason=f"Invalid image format: {e}",
            )

        # Check format
        if image.format not in ImageService.SUPPORTED_FORMATS:
            return ImageValidationResult(
                is_valid=False,
                reason=f"Unsupported format: {image.format} (supported: {', '.join(ImageService.SUPPORTED_FORMATS)})",
            )

        # Check dimensions
        width, height = image.size
        if width < ImageService.MIN_WIDTH or height < ImageService.MIN_HEIGHT:
            return ImageValidationResult(
                is_valid=False,
                reason=f"Image too small: {width}x{height} (min {ImageService.MIN_WIDTH}x{ImageService.MIN_HEIGHT})",
                width=width,
                height=height,
                size_kb=size_mb * 1024,
            )

        # Check resolution
        resolution = width * height
        if resolution < ImageService.MIN_RESOLUTION_PIXELS:
            return ImageValidationResult(
                is_valid=False,
                reason=f"Resolution too low: {resolution} pixels (min {ImageService.MIN_RESOLUTION_PIXELS})",
                width=width,
                height=height,
                size_kb=size_mb * 1024,
            )

        return ImageValidationResult(
            is_valid=True,
            width=width,
            height=height,
            size_kb=size_mb * 1024,
        )

    @staticmethod
    def strip_exif(image_data: bytes) -> bytes:
        """
        Remove EXIF data from image (privacy protection).
        
        Args:
            image_data: Image bytes
            
        Returns:
            Image bytes with EXIF stripped
        """
        if not HAS_PIL:
            logger.warning("Pillow not installed; cannot strip EXIF")
            return image_data

        try:
            image = Image.open(io.BytesIO(image_data))
            
            # Check for EXIF data
            try:
                exif_data = image._getexif()
                if exif_data:
                    logger.info(f"Found EXIF data with {len(exif_data)} tags; stripping")
            except (AttributeError, KeyError):
                exif_data = None

            # Remove EXIF by creating new image without it
            image_copy = Image.new(image.mode, image.size)
            image_copy.putdata(image.getdata())
            
            # Save without EXIF
            output = io.BytesIO()
            image_copy.save(output, format=image.format, exif=b"")
            return output.getvalue()
        except Exception as e:
            logger.warning(f"Failed to strip EXIF: {e}; returning original image")
            return image_data

    @staticmethod
    def resize_image(image_data: bytes, width: int = 224, height: int = 224) -> bytes:
        """
        Resize image to target dimensions.
        
        Args:
            image_data: Image bytes
            width: Target width (default 224 for model input)
            height: Target height (default 224 for model input)
            
        Returns:
            Resized image bytes
            
        Raises:
            ValueError: If image cannot be processed
        """
        if not HAS_PIL:
            raise ValueError("Pillow not installed; cannot resize image")

        try:
            image = Image.open(io.BytesIO(image_data))
            
            # Resize with high-quality resampling
            image_resized = image.resize((width, height), Image.Resampling.LANCZOS)
            
            # Save with quality settings
            output = io.BytesIO()
            image_resized.save(output, format="JPEG", quality=90)
            return output.getvalue()
        except Exception as e:
            raise ValueError(f"Failed to resize image: {e}")

    @staticmethod
    def normalize_image(image_data: bytes) -> tuple[list[list[list[float]]], int, int]:
        """
        Load image and normalize for model inference (ImageNet normalization).
        
        Args:
            image_data: Image bytes
            
        Returns:
            Tuple of (normalized_array, width, height)
            
        Raises:
            ValueError: If image cannot be processed
        """
        if not HAS_PIL:
            raise ValueError("Pillow not installed; cannot normalize image")

        try:
            import numpy as np
            
            # Open and resize
            image = Image.open(io.BytesIO(image_data))
            image = image.convert("RGB")
            image = image.resize((224, 224), Image.Resampling.LANCZOS)
            
            # Convert to numpy array
            img_array = np.array(image, dtype=np.float32) / 255.0
            
            # ImageNet normalization
            mean = np.array([0.485, 0.456, 0.406])
            std = np.array([0.229, 0.224, 0.225])
            img_normalized = (img_array - mean) / std
            
            # Convert to list format for JSON serialization if needed
            return img_normalized.tolist(), image.width, image.height
        except Exception as e:
            raise ValueError(f"Failed to normalize image: {e}")

    @staticmethod
    def compute_image_hash(image_data: bytes) -> str:
        """
        Compute SHA256 hash of image for deduplication.
        
        Args:
            image_data: Image bytes
            
        Returns:
            Hex string of SHA256 hash
        """
        import hashlib
        
        return hashlib.sha256(image_data).hexdigest()
