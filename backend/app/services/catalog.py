"""Supported crops/classes and the decision table, loaded from /shared (single source of truth)."""

import json
import re
from functools import lru_cache
from pathlib import Path

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.db.models import Crop

_CODE_RE = re.compile(r"[a-z][a-z0-9_]{0,31}")


def _shared() -> Path:
    return Path(get_settings().shared_dir)


@lru_cache
def load_label_map(crop_code: str) -> dict | None:
    if not _CODE_RE.fullmatch(crop_code or ""):
        return None
    path = _shared() / f"label_map_{crop_code}.json"
    if not path.is_file():
        return None
    return json.loads(path.read_text(encoding="utf-8"))


def available_crop_codes() -> list[str]:
    return sorted(p.stem.removeprefix("label_map_") for p in _shared().glob("label_map_*.json"))


def class_info(crop_code: str, class_code: str) -> dict | None:
    label_map = load_label_map(crop_code)
    if label_map is None:
        return None
    return next((c for c in label_map["classes"] if c["code"] == class_code), None)


@lru_cache
def load_decision_rules() -> dict:
    return json.loads((_shared() / "decision_rules.json").read_text(encoding="utf-8"))


def seed_crops(db: Session) -> None:
    for code in available_crop_codes():
        label_map = load_label_map(code)
        classes = [
            {k: c[k] for k in ("index", "code", "display_name", "is_healthy")} for c in label_map["classes"]
        ]
        crop = db.scalar(select(Crop).where(Crop.code == code))
        if crop is None:
            db.add(
                Crop(
                    code=code,
                    display_name=label_map["display_name"],
                    class_map_version=label_map["class_map_version"],
                    classes=classes,
                )
            )
        else:
            crop.display_name = label_map["display_name"]
            crop.class_map_version = label_map["class_map_version"]
            crop.classes = classes
    db.commit()
