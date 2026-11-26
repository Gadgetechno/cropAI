"""Custom exceptions for CropCare API."""

from typing import Any, Optional


class CropCareException(Exception):
    """Base exception for all CropCare errors."""

    def __init__(
        self,
        message: str,
        error_code: str,
        status_code: int = 500,
        details: Optional[dict[str, Any]] = None,
    ):
        self.message = message
        self.error_code = error_code
        self.status_code = status_code
        self.details = details or {}
        super().__init__(self.message)


class AuthenticationError(CropCareException):
    """Raised when authentication fails (401)."""

    def __init__(self, message: str = "Authentication failed", details: Optional[dict[str, Any]] = None):
        super().__init__(
            message=message,
            error_code="AUTH_ERROR",
            status_code=401,
            details=details,
        )


class AuthorizationError(CropCareException):
    """Raised when user is not authorized (403)."""

    def __init__(self, message: str = "Insufficient permissions", details: Optional[dict[str, Any]] = None):
        super().__init__(
            message=message,
            error_code="AUTHZ_ERROR",
            status_code=403,
            details=details,
        )


class ValidationError(CropCareException):
    """Raised when input validation fails (422)."""

    def __init__(self, message: str = "Validation failed", details: Optional[dict[str, Any]] = None):
        super().__init__(
            message=message,
            error_code="VALIDATION_ERROR",
            status_code=422,
            details=details,
        )


class ResourceNotFoundError(CropCareException):
    """Raised when a resource is not found (404)."""

    def __init__(self, resource_type: str, resource_id: Any = None):
        message = f"{resource_type} not found"
        if resource_id:
            message += f" (ID: {resource_id})"
        super().__init__(
            message=message,
            error_code="NOT_FOUND",
            status_code=404,
            details={"resource_type": resource_type, "resource_id": str(resource_id) if resource_id else None},
        )


class ConflictError(CropCareException):
    """Raised when there's a conflict (409)."""

    def __init__(self, message: str = "Resource conflict", details: Optional[dict[str, Any]] = None):
        super().__init__(
            message=message,
            error_code="CONFLICT",
            status_code=409,
            details=details,
        )


class DuplicateResourceError(ConflictError):
    """Raised when trying to create a duplicate resource."""

    def __init__(self, resource_type: str, field: str = "id"):
        super().__init__(
            message=f"{resource_type} already exists",
            details={"resource_type": resource_type, "conflict_field": field},
        )


class InternalServerError(CropCareException):
    """Raised for internal server errors (500)."""

    def __init__(self, message: str = "Internal server error", details: Optional[dict[str, Any]] = None):
        super().__init__(
            message=message,
            error_code="INTERNAL_ERROR",
            status_code=500,
            details=details,
        )


class ServiceUnavailableError(CropCareException):
    """Raised when a service is temporarily unavailable (503)."""

    def __init__(self, message: str = "Service temporarily unavailable", details: Optional[dict[str, Any]] = None):
        super().__init__(
            message=message,
            error_code="SERVICE_UNAVAILABLE",
            status_code=503,
            details=details,
        )


class ModelInferenceError(ServiceUnavailableError):
    """Raised when ML model inference fails."""

    def __init__(self, reason: str = "Model inference failed"):
        super().__init__(
            message=f"Disease detection service temporarily unavailable: {reason}",
            details={"service": "ml_inference", "reason": reason},
        )


class WeatherServiceError(ServiceUnavailableError):
    """Raised when weather API is unavailable."""

    def __init__(self, reason: str = "Weather service unreachable"):
        super().__init__(
            message=f"Weather service temporarily unavailable: {reason}",
            details={"service": "weather_api", "reason": reason},
        )


class ImageProcessingError(ValidationError):
    """Raised when image processing fails."""

    def __init__(self, reason: str = "Invalid image"):
        super().__init__(
            message=f"Image processing failed: {reason}",
            details={"validation_field": "image", "reason": reason},
        )
