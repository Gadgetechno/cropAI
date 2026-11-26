import uuid

from fastapi import APIRouter, HTTPException, status
from sqlalchemy import select

from app.api.deps import DB, CurrentUser, get_owned_farm
from app.core.security import encrypt_coordinates
from app.db.models import Farm
from app.schemas import FarmIn, FarmOut
from app.services.catalog import load_label_map

router = APIRouter(prefix="/farms", tags=["farms"])


def _coarse(value: float) -> float:
    return round(value, 1)  # ~11 km; the only resolution used for weather or returned to clients


@router.post("", response_model=FarmOut, status_code=status.HTTP_201_CREATED)
def create_farm(body: FarmIn, user: CurrentUser, db: DB) -> FarmOut:
    if load_label_map(body.default_crop_code) is None:
        raise HTTPException(status_code=422, detail="Unsupported crop_code")
    farm = Farm(
        user_id=user.id,
        name=body.name.strip(),
        coarse_location=body.coarse_location,
        coarse_latitude=_coarse(body.latitude),
        coarse_longitude=_coarse(body.longitude),
        coordinates_encrypted=encrypt_coordinates(body.latitude, body.longitude),
        timezone=body.timezone,
        default_crop_code=body.default_crop_code,
    )
    db.add(farm)
    db.commit()
    return FarmOut.model_validate(farm)


@router.get("", response_model=list[FarmOut])
def list_farms(user: CurrentUser, db: DB) -> list[FarmOut]:
    farms = db.scalars(select(Farm).where(Farm.user_id == user.id).order_by(Farm.created_at)).all()
    return [FarmOut.model_validate(f) for f in farms]


@router.get("/{farm_id}", response_model=FarmOut)
def get_farm(farm_id: uuid.UUID, user: CurrentUser, db: DB) -> FarmOut:
    return FarmOut.model_validate(get_owned_farm(db, user, farm_id))


@router.delete("/{farm_id}", status_code=204)
def delete_farm(farm_id: uuid.UUID, user: CurrentUser, db: DB) -> None:
    db.delete(get_owned_farm(db, user, farm_id))
    db.commit()
