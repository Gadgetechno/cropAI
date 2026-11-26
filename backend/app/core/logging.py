"""Structured logging configuration for CropCare API."""

import json
import logging
import sys
import uuid
from contextvars import ContextVar
from datetime import datetime, timezone
from typing import Any

from app.core.config import get_settings

# Context variable for request ID (injected by middleware)
request_id_var: ContextVar[str] = ContextVar("request_id", default="")
user_id_var: ContextVar[str] = ContextVar("user_id", default="")


class StructuredFormatter(logging.Formatter):
    """JSON formatter for structured logging."""

    def format(self, record: logging.LogRecord) -> str:
        """Format log record as JSON."""
        log_data = {
            "timestamp": datetime.now(timezone.utc).isoformat().replace("+00:00", "Z"),
            "level": record.levelname,
            "logger": record.name,
            "message": record.getMessage(),
            "request_id": request_id_var.get() or None,
            "user_id": user_id_var.get() or None,
        }

        # Add extra fields from record
        if hasattr(record, "extra") and isinstance(record.extra, dict):
            log_data.update(record.extra)

        # Add exception info if present
        if record.exc_info:
            log_data["exception"] = {
                "type": record.exc_info[0].__name__ if record.exc_info[0] else None,
                "message": str(record.exc_info[1]) if record.exc_info[1] else None,
                "traceback": self.formatException(record.exc_info) if record.exc_info else None,
            }

        # Remove PII from logs (email, passwords, tokens)
        self._sanitize(log_data)

        return json.dumps(log_data)

    @staticmethod
    def _sanitize(obj: Any) -> None:
        """Remove PII from log data recursively."""
        pii_keys = {"password", "token", "credential", "secret", "api_key", "email", "phone"}

        if isinstance(obj, dict):
            for key in list(obj.keys()):
                if key.lower() in pii_keys:
                    obj[key] = "***REDACTED***"
                else:
                    StructuredFormatter._sanitize(obj[key])
        elif isinstance(obj, list):
            for item in obj:
                StructuredFormatter._sanitize(item)


class ContextAwareLogger(logging.Logger):
    """Logger that injects request/user context."""

    def _log(self, level, msg, args, exc_info=None, extra=None, stack_info=None, **kwargs):
        """Override _log to inject context."""
        if extra is None:
            extra = {}
        if not isinstance(extra, dict):
            extra = {}

        # Inject context if not present
        if "request_id" not in extra:
            rid = request_id_var.get()
            if rid:
                extra["request_id"] = rid
        if "user_id" not in extra:
            uid = user_id_var.get()
            if uid:
                extra["user_id"] = uid

        # Store extra in record for formatter
        if extra:
            self.extra = extra

        super()._log(level, msg, args, exc_info=exc_info, extra=extra, stack_info=stack_info, **kwargs)


def setup_logging() -> None:
    """Configure structured logging for the application."""
    settings = get_settings()

    # Set custom logger class
    logging.setLoggerClass(ContextAwareLogger)

    # Create root logger
    root_logger = logging.getLogger()
    is_dev = settings.env == "development"
    root_logger.setLevel(logging.DEBUG if is_dev else logging.INFO)

    # Remove default handlers
    for handler in root_logger.handlers[:]:
        root_logger.removeHandler(handler)

    # Create console handler
    console_handler = logging.StreamHandler(sys.stdout)
    console_handler.setLevel(logging.DEBUG if is_dev else logging.INFO)

    # Use structured formatter
    formatter = StructuredFormatter()
    console_handler.setFormatter(formatter)
    root_logger.addHandler(console_handler)

    # Suppress noisy third-party loggers
    logging.getLogger("sqlalchemy.engine").setLevel(logging.WARNING)
    logging.getLogger("sqlalchemy.pool").setLevel(logging.WARNING)
    logging.getLogger("uvicorn.access").setLevel(logging.INFO)


def get_logger(name: str) -> logging.Logger:
    """Get a logger instance."""
    return logging.getLogger(name)
