from datetime import datetime

from fastapi import APIRouter, Query
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError

from app.api.deps import DB, CurrentUser
from app.db.models import Crop, Diagnosis, Farm
from app.schemas import DiagnosisOut, DiagnosisPage, DiagnosisSyncIn, DiagnosisSyncOut, SyncResultItem
from app.services.catalog import class_info

router = APIRouter(prefix="/diagnoses", tags=["diagnoses"])


def _out(d: Diagnosis, crop_code: str) -> DiagnosisOut:
    return DiagnosisOut(
        id=d.id, client_id=d.client_id, crop_code=crop_code, farm_id=d.farm_id,
        predicted_class=d.predicted_class, confidence=d.confidence, abstained=d.abstained,
        abstain_reason=d.abstain_reason, model_version=d.model_version, quality_flags=d.quality_flags,
        captured_at=d.captured_at, synced_at=d.synced_at,
    )


@router.post("/sync", response_model=DiagnosisSyncOut)
def sync(body: DiagnosisSyncIn, user: CurrentUser, db: DB) -> DiagnosisSyncOut:
    """Idempotent batch upload keyed by (user, client_id). Re-sending the same items is safe."""
    crops = {c.code: c for c in db.scalars(select(Crop)).all()}
    owned_farms = set(db.scalars(select(Farm.id).where(Farm.user_id == user.id)).all())
    results: list[SyncResultItem] = []
    seen: set[str] = set()

    for item in body.items:
        if item.client_id in seen:
            results.append(SyncResultItem(client_id=item.client_id, status="duplicate"))
            continue
        seen.add(item.client_id)

        existing = db.scalar(
            select(Diagnosis).where(Diagnosis.user_id == user.id, Diagnosis.client_id == item.client_id)
        )
        if existing is not None:
            results.append(SyncResultItem(client_id=item.client_id, status="duplicate", id=existing.id))
            continue

        crop = crops.get(item.crop_code)
        error = None
        if crop is None:
            error = "unsupported crop_code"
        elif item.farm_id is not None and item.farm_id not in owned_farms:
            error = "farm not found"
        elif not item.abstained and (
            item.predicted_class is None or class_info(item.crop_code, item.predicted_class) is None
        ):
            error = "predicted_class is not a supported class for this crop"
        if error:
            results.append(SyncResultItem(client_id=item.client_id, status="rejected", error=error))
            continue

        diag = Diagnosis(
            client_id=item.client_id,
            user_id=user.id,
            farm_id=item.farm_id,
            crop_id=crop.id,
            # An abstained result is never stored as a definitive class.
            predicted_class=None if item.abstained else item.predicted_class,
            confidence=item.confidence,
            abstained=item.abstained,
            abstain_reason=item.abstain_reason if item.abstained else None,
            model_version=item.model_version,
            quality_flags=item.quality_flags,
            captured_at=item.captured_at,
        )
        db.add(diag)
        try:
            db.commit()
        except IntegrityError:
            db.rollback()
            existing = db.scalar(
                select(Diagnosis).where(Diagnosis.user_id == user.id, Diagnosis.client_id == item.client_id)
            )
            results.append(
                SyncResultItem(client_id=item.client_id, status="duplicate", id=existing.id if existing else None)
            )
            continue
        results.append(SyncResultItem(client_id=item.client_id, status="created", id=diag.id))
    return DiagnosisSyncOut(results=results)


@router.get("", response_model=DiagnosisPage)
def history(
    user: CurrentUser,
    db: DB,
    limit: int = Query(default=50, ge=1, le=200),
    before: datetime | None = Query(default=None, description="Cursor: return items captured before this time"),
    crop_code: str | None = None,
    predicted_class: str | None = None,
) -> DiagnosisPage:
    q = (
        select(Diagnosis, Crop.code)
        .join(Crop, Crop.id == Diagnosis.crop_id)
        .where(Diagnosis.user_id == user.id)
    )
    if before is not None:
        q = q.where(Diagnosis.captured_at < before)
    if crop_code:
        q = q.where(Crop.code == crop_code)
    if predicted_class:
        q = q.where(Diagnosis.predicted_class == predicted_class)
    rows = db.execute(q.order_by(Diagnosis.captured_at.desc()).limit(limit + 1)).all()
    items = [_out(d, code) for d, code in rows[:limit]]
    next_before = items[-1].captured_at if len(rows) > limit else None
    return DiagnosisPage(items=items, next_before=next_before)
