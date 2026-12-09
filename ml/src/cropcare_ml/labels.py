"""Label map utilities. The shared JSON file is the single source of truth for class indices."""

import json
import re
from dataclasses import dataclass
from pathlib import Path


def normalise(name: str) -> str:
    return re.sub(r"[^a-z0-9]", "", name.lower())


@dataclass(frozen=True)
class LabelMap:
    crop_code: str
    version: str
    codes: list[str]
    display_names: list[str]
    healthy_index: int
    aliases: dict[str, dict[str, int]]  # source -> normalised folder name -> index
    rejection_index: int | None = None

    @property
    def num_classes(self) -> int:
        return len(self.codes)

    def index_for(self, source: str, folder_name: str) -> int | None:
        return self.aliases.get(source, {}).get(normalise(folder_name))


def load_label_map(path: str | Path, include_rejection: bool = False) -> LabelMap:
    data = json.loads(Path(path).read_text(encoding="utf-8"))
    classes = sorted(data["classes"], key=lambda c: c["index"])
    if [c["index"] for c in classes] != list(range(len(classes))):
        raise ValueError("label map indices must be contiguous from 0")
    aliases: dict[str, dict[str, int]] = {"plantvillage": {}, "plantdoc": {}, "field": {}}
    for c in classes:
        for source in ("plantvillage", "plantdoc"):
            for alias in c.get(source, []):
                aliases[source][normalise(alias)] = c["index"]
        # Field images are expected to be stored in folders named by class code.
        aliases["field"][normalise(c["code"])] = c["index"]
    healthy = [c["index"] for c in classes if c["is_healthy"]]
    if len(healthy) < 1:
        raise ValueError("at least one healthy class expected")

    codes = [c["code"] for c in classes]
    display_names = [c["display_name"] for c in classes]
    rejection_index = None
    if include_rejection:
        rejection_index = len(codes)
        codes.append("not_a_tomato_leaf")
        display_names.append("Not a tomato leaf")
        aliases["field"][normalise("not_a_tomato_leaf")] = rejection_index

    return LabelMap(
        crop_code=data["crop_code"],
        version=data["class_map_version"],
        codes=codes,
        display_names=display_names,
        healthy_index=healthy[0],
        aliases=aliases,
        rejection_index=rejection_index,
    )
