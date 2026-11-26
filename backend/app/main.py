import logging
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app import __doc__ as _doc
from app.api.routes import alerts, assistant, auth, diagnoses, farms, profile, risk, weather
from app.core.config import get_settings
from app.db.models import Base
from app.db.session import SessionLocal, engine
from app.services.catalog import seed_crops

API_PREFIX = "/api/v1"
logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
# Request lines can contain query strings; keep uvicorn access logs, but never log auth headers/bodies.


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
if settings.cors_origins:
    app.add_middleware(
        CORSMiddleware,
        allow_origins=settings.cors_origins,
        allow_methods=["GET", "POST", "PATCH", "DELETE"],
        allow_headers=["Authorization", "Content-Type"],
    )

for r in (auth.router, profile.router, farms.router, diagnoses.router, weather.router, risk.router, alerts.router, assistant.router):
    app.include_router(r, prefix=API_PREFIX)


@app.get("/healthz", tags=["ops"])
def healthz() -> dict:
    return {"status": "ok"}
