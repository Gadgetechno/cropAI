from fastapi import APIRouter
from sqlalchemy import select

from app.api.deps import DB, CurrentUser
from app.db.models import Crop
from app.schemas import CropOut, UserOut, UserUpdate

router = APIRouter(tags=["profile"])


@router.get("/me", response_model=UserOut)
def me(user: CurrentUser) -> UserOut:
    return UserOut.model_validate(user)


@router.patch("/me", response_model=UserOut)
def update_me(body: UserUpdate, user: CurrentUser, db: DB) -> UserOut:
    for field, value in body.model_dump(exclude_unset=True).items():
        if value is not None:
            setattr(user, field, value)
    db.commit()
    return UserOut.model_validate(user)


@router.delete("/me", status_code=204)
def delete_me(user: CurrentUser, db: DB) -> None:
    """Right to erasure: removes the account and (by cascade) farms, diagnoses, alerts and devices."""
    db.delete(user)
    db.commit()


@router.get("/crops", response_model=list[CropOut])
def crops(_: CurrentUser, db: DB) -> list[CropOut]:
    return [CropOut.model_validate(c) for c in db.scalars(select(Crop).order_by(Crop.code)).all()]
