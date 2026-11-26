"""Middleware for logging, error handling, and context injection."""

import uuid
from typing import Callable

from fastapi import Request, Response
from starlette.middleware.base import BaseHTTPMiddleware

from app.core.logging import get_logger, request_id_var, user_id_var


logger = get_logger(__name__)


class RequestContextMiddleware(BaseHTTPMiddleware):
    """Middleware to inject request ID and user context."""

    async def dispatch(self, request: Request, call_next: Callable) -> Response:
        """Add request ID and extract user from token."""
        # Generate or extract request ID
        request_id = request.headers.get("X-Request-ID", str(uuid.uuid4()))
        request_id_var.set(request_id)

        # Try to extract user_id from token (decoded in dependencies)
        # For now, we'll set it from a header if present (should come from JWT decode)
        user_id = request.headers.get("X-User-ID")
        if user_id:
            user_id_var.set(user_id)

        # Add request ID to response headers
        response = await call_next(request)
        response.headers["X-Request-ID"] = request_id

        return response


class LoggingMiddleware(BaseHTTPMiddleware):
    """Middleware to log HTTP requests and responses."""

    async def dispatch(self, request: Request, call_next: Callable) -> Response:
        """Log request and response details."""
        method = request.method
        path = request.url.path
        query_string = request.url.query

        # Log request
        logger.debug(
            "HTTP request received",
            extra={
                "http": {
                    "method": method,
                    "path": path,
                    "query": query_string or None,
                    "client": request.client.host if request.client else None,
                }
            },
        )

        # Call endpoint
        response = await call_next(request)

        # Log response (avoid logging sensitive data like tokens in response body)
        logger.debug(
            "HTTP response sent",
            extra={
                "http": {
                    "method": method,
                    "path": path,
                    "status": response.status_code,
                }
            },
        )

        return response
