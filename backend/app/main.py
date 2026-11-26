from contextlib import asynccontextmanager

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy.exc import IntegrityError, SQLAlchemyError

from app import __doc__ as _doc
from app.api.middleware import LoggingMiddleware, RequestContextMiddleware
from app.api.routes import alerts, auth, diagnoses, farms, profile, risk, weather
from app.core.config import get_settings
from app.core.exceptions import CropCareException
from app.core.logging import get_logger, request_id_var, setup_logging
from app.db.models import Base
from app.db.session import SessionLocal, engine
from app.schemas import ErrorResponse
from app.services.catalog import seed_crops
from app.services.diagnosis_service import DiagnosisService

API_PREFIX = "/api/v1"
setup_logging()
logger = get_logger(__name__)

# Initialize diagnosis service with pre-trained model
def init_diagnosis_service():
    """Initialize ML model on startup"""
    try:
        model_path = get_settings().model_path
        calib_path = get_settings().calibration_path
        diagnosis_service = DiagnosisService(model_path=model_path, calibration_path=calib_path)
        logger.info("✅ Diagnosis service initialized")
        return diagnosis_service
    except Exception as e:
        logger.warning(f"Failed to initialize diagnosis service: {e}")
        return DiagnosisService()  # Fallback to mock


@asynccontextmanager
async def lifespan(_: FastAPI):
    if get_settings().auto_create_tables:
        Base.metadata.create_all(engine)
    with SessionLocal() as db:
        seed_crops(db)
    yield


app = FastAPI(
    title="CropCare AI API",
    version="0.1.0",
    description=(_doc or "") + " Advisory decision support only; not a laboratory diagnosis.",
    lifespan=lifespan,
)

settings = get_settings()

# Add middleware (order matters: innermost first)
app.add_middleware(RequestContextMiddleware)
app.add_middleware(LoggingMiddleware)

if settings.cors_origins:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.cors_origins,
        allow_methods=["GET", "POST", "PATCH", "DELETE"],
        allow_headers=["Authorization", "Content-Type", "X-Request-ID"],
    )

for r in (auth.router, profile.router, farms.router, diagnoses.router, weather.router, risk.router, alerts.router):
    # auth router has full /api/v1/auth prefix, others need /api/v1 added
    if r.prefix and r.prefix.startswith("/api"):
        app.include_router(r)
    else:
        app.include_router(r, prefix=API_PREFIX)


# ===== Exception Handlers =====


@app.exception_handler(CropCareException)
async def cropcare_exception_handler(request: Request, exc: CropCareException):
    """Handle custom CropCare exceptions."""
    logger.warning(
        f"{exc.error_code}: {exc.message}",
        extra={"error_code": exc.error_code, "status_code": exc.status_code, "details": exc.details},
    )

    return JSONResponse(
        status_code=exc.status_code,
        content=ErrorResponse(
            detail=exc.message,
            error_code=exc.error_code,
            status_code=exc.status_code,
            request_id=request_id_var.get(),
            details=exc.details if exc.details else None,
        ).model_dump(exclude_none=True),
    )


@app.exception_handler(RequestValidationError)
async def validation_exception_handler(request: Request, exc: RequestValidationError):
    """Handle Pydantic validation errors."""
    errors = []
    for error in exc.errors():
        field = ".".join(str(x) for x in error["loc"][1:])  # Skip "body"
        errors.append({"field": field, "message": error["msg"], "type": error["type"]})

    logger.warning(
        "Validation error",
        extra={"validation_errors": errors},
    )

    return JSONResponse(
        status_code=422,
        content=ErrorResponse(
            detail="Validation failed",
            error_code="VALIDATION_ERROR",
            status_code=422,
            request_id=request_id_var.get(),
            details={"validation_errors": errors},
        ).model_dump(exclude_none=True),
    )


@app.exception_handler(IntegrityError)
async def integrity_error_handler(request: Request, exc: IntegrityError):
    """Handle database integrity errors (e.g., unique constraint violations)."""
    logger.warning(
        "Database integrity error",
        extra={"error": str(exc.orig)},
        exc_info=True,
    )

    # Try to identify the specific constraint
    error_msg = str(exc.orig).lower()
    if "unique" in error_msg or "duplicate" in error_msg:
        detail = "Resource already exists"
        error_code = "CONFLICT"
        status_code = 409
    else:
        detail = "Invalid data"
        error_code = "VALIDATION_ERROR"
        status_code = 422

    return JSONResponse(
        status_code=status_code,
        content=ErrorResponse(
            detail=detail,
            error_code=error_code,
            status_code=status_code,
            request_id=request_id_var.get(),
        ).model_dump(exclude_none=True),
    )


@app.exception_handler(SQLAlchemyError)
async def sqlalchemy_error_handler(request: Request, exc: SQLAlchemyError):
    """Handle SQLAlchemy errors."""
    logger.error(
        "Database error",
        extra={"error": str(exc)},
        exc_info=True,
    )

    return JSONResponse(
        status_code=500,
        content=ErrorResponse(
            detail="Internal server error",
            error_code="INTERNAL_ERROR",
            status_code=500,
            request_id=request_id_var.get(),
        ).model_dump(exclude_none=True),
    )


@app.exception_handler(Exception)
async def general_exception_handler(request: Request, exc: Exception):
    """Handle all uncaught exceptions."""
    logger.error(
        f"Unhandled exception: {exc.__class__.__name__}",
        extra={"exception_type": exc.__class__.__name__, "exception_message": str(exc)},
        exc_info=True,
    )

    return JSONResponse(
        status_code=500,
        content=ErrorResponse(
            detail="Internal server error",
            error_code="INTERNAL_ERROR",
            status_code=500,
            request_id=request_id_var.get(),
        ).model_dump(exclude_none=True),
    )


@app.get("/healthz", tags=["ops"])
def healthz() -> dict:
    return {"status": "ok"}
