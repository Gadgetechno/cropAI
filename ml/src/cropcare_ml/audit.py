"""Dataset audit + manifest builder.

* walks PlantVillage / PlantDoc / field folders and maps folder names through the shared label map
* records unmapped folders (reported, never silently dropped)
* detects corrupt images, exact duplicates (SHA-256) and near duplicates (64-bit dHash, Hamming <= t)
* clusters duplicates (union-find) and assigns train/val/test splits PER CLUSTER on ORIGINAL images,
  so augmentation and duplicates can never leak across splits
* writes manifest CSV + JSON audit report (class counts per source/split)

Usage:
  python -m cropcare_ml.audit --label-map ../shared/label_map_tomato.json \
      --plantvillage data/raw/PlantVillage --plantdoc data/raw/PlantDoc-Dataset \
      [--field data/raw/field] --out data/manifests/tomato_manifest.csv
"""

import argparse
import hashlib
import json
import random
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
import pandas as pd
from PIL import Image, UnidentifiedImageError
from tqdm import tqdm

from cropcare_ml.labels import load_label_map

IMG_EXT = {".jpg", ".jpeg", ".png", ".bmp", ".webp"}


def dhash(img: Image.Image, size: int = 8) -> int:
    g = np.asarray(img.convert("L").resize((size + 1, size), Image.BILINEAR), dtype=np.int16)
    bits = (g[:, 1:] > g[:, :-1]).flatten()
    return int("".join("1" if b else "0" for b in bits), 2)


class UnionFind:
    def __init__(self, n: int):
        self.p = list(range(n))

    def find(self, x: int) -> int:
        while self.p[x] != x:
            self.p[x] = self.p[self.p[x]]
            x = self.p[x]
        return x

    def union(self, a: int, b: int) -> None:
        ra, rb = self.find(a), self.find(b)
        if ra != rb:
            self.p[rb] = ra


def scan(root: Path, source: str, lm, existing_split: bool, include_rejection: bool = False) -> tuple[list[dict], Counter]:
    """existing_split=True keeps a dataset's own train/test folders (PlantDoc ships train/ and test/)."""
    rows, unmapped = [], Counter()
    for path in sorted(root.rglob("*")):
        if path.suffix.lower() not in IMG_EXT or not path.is_file():
            continue
        class_folder = path.parent.name
        idx = lm.index_for(source, class_folder)
        if idx is None:
            if include_rejection and lm.rejection_index is not None:
                idx = lm.rejection_index
            else:
                unmapped[class_folder] += 1
                continue
        preset = None
        if existing_split:
            parts = {p.lower() for p in path.relative_to(root).parts[:-2]}
            preset = "test" if "test" in parts else ("train" if "train" in parts else None)
        rows.append({"path": str(path.resolve()), "source": source, "label_index": idx,
                     "label_code": lm.codes[idx], "preset_split": preset})
    return rows, unmapped


def inspect(rows: list[dict]) -> None:
    for r in tqdm(rows, desc="hashing"):
        try:
            data = Path(r["path"]).read_bytes()
            r["sha256"] = hashlib.sha256(data).hexdigest()
            with Image.open(r["path"]) as im:
                im.verify()
            with Image.open(r["path"]) as im:
                im = im.convert("RGB")
                r["width"], r["height"] = im.size
                r["dhash"] = dhash(im)
            r["corrupt"] = False
        except (UnidentifiedImageError, OSError, ValueError):
            r.update(sha256=None, width=None, height=None, dhash=None, corrupt=True)


def cluster(rows: list[dict], hamming: int) -> list[int]:
    uf = UnionFind(len(rows))
    by_sha: dict[str, int] = {}
    for i, r in enumerate(rows):
        if r["corrupt"]:
            continue
        if r["sha256"] in by_sha:
            uf.union(by_sha[r["sha256"]], i)
        else:
            by_sha[r["sha256"]] = i
    # Near-duplicates: bucket by 4 x 16-bit bands (pigeonhole: Hamming<=3 shares >=1 band exactly).
    valid = [i for i, r in enumerate(rows) if not r["corrupt"]]
    hashes = np.array([rows[i]["dhash"] for i in valid], dtype=np.uint64)
    for band in range(4):
        buckets: dict[int, list[int]] = defaultdict(list)
        for j, h in enumerate(hashes):
            buckets[(int(h) >> (16 * band)) & 0xFFFF].append(j)
        for members in buckets.values():
            if len(members) < 2 or len(members) > 500:
                continue
            for a_pos, a in enumerate(members):
                for b in members[a_pos + 1:]:
                    if bin(int(hashes[a]) ^ int(hashes[b])).count("1") <= hamming:
                        uf.union(valid[a], valid[b])
    return [uf.find(i) for i in range(len(rows))]


def assign_splits(df: pd.DataFrame, val: float, test: float, seed: int) -> pd.Series:
    """Stratified-by-label split at cluster level. Preset splits (PlantDoc test) are honoured."""
    rng = random.Random(seed)
    split = pd.Series(index=df.index, dtype=object)
    for (source, _label), group in df.groupby(["source", "label_index"]):
        clusters = sorted(group["cluster"].unique())
        rng.shuffle(clusters)
        n = len(clusters)
        has_preset_test = (group["preset_split"] == "test").any()
        n_test = 0 if (source == "plantdoc" and has_preset_test) else max(1, round(n * test)) if n >= 3 else 0
        n_val = max(1, round(n * val)) if n >= 3 else 0
        test_c, val_c = set(clusters[:n_test]), set(clusters[n_test:n_test + n_val])
        for i, row in group.iterrows():
            if row["preset_split"] == "test":
                split[i] = "test"
            elif row["cluster"] in test_c:
                split[i] = "test"
            elif row["cluster"] in val_c:
                split[i] = "val"
            else:
                split[i] = "train"
    # A cluster must never span splits (e.g. a PlantDoc preset-test image duplicated in train).
    worst = df.assign(split=split).groupby("cluster")["split"].agg(lambda s: "test" if "test" in set(s) else
                                                                     ("val" if "val" in set(s) else "train"))
    return df["cluster"].map(worst)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--label-map", required=True)
    ap.add_argument("--plantvillage")
    ap.add_argument("--plantdoc")
    ap.add_argument("--field")
    ap.add_argument("--out", required=True)
    ap.add_argument("--val", type=float, default=0.15)
    ap.add_argument("--test", type=float, default=0.15)
    ap.add_argument("--hamming", type=int, default=3)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--include-rejection", action="store_true", help="Map unmapped non-tomato folders to not_a_tomato_leaf")
    args = ap.parse_args()

    lm = load_label_map(args.label_map, include_rejection=args.include_rejection)
    rows, unmapped = [], {}
    for source, root, preset in (("plantvillage", args.plantvillage, False), ("plantdoc", args.plantdoc, True),
                                 ("field", args.field, False)):
        if root:
            r, u = scan(Path(root), source, lm, preset, include_rejection=args.include_rejection)
            rows += r
            unmapped[source] = dict(u)
    if not rows:
        raise SystemExit("no images found for the label map; check paths and folder names")

    inspect(rows)
    clusters = cluster(rows, args.hamming)
    df = pd.DataFrame(rows)
    df["cluster"] = clusters
    df["cluster_size"] = df.groupby("cluster")["path"].transform("count")
    corrupt = df[df["corrupt"]]
    df = df[~df["corrupt"]].copy()
    df["split"] = assign_splits(df, args.val, args.test, args.seed)

    cross_label = df.groupby("cluster")["label_index"].nunique()
    cross_source = df.groupby("cluster")["source"].nunique()
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    df.drop(columns=["preset_split"]).to_csv(out, index=False)

    report = {
        "label_map_version": lm.version,
        "total_images": int(len(df)),
        "corrupt_images": corrupt["path"].tolist(),
        "unmapped_folders": unmapped,
        "duplicate_clusters": int((df.groupby("cluster").size() > 1).sum()),
        "images_in_duplicate_clusters": int((df["cluster_size"] > 1).sum()),
        "clusters_with_conflicting_labels": int((cross_label > 1).sum()),
        "clusters_spanning_sources": int((cross_source > 1).sum()),
        "counts": {
            f"{s}/{sp}": {lm.codes[k]: int(v) for k, v in g["label_index"].value_counts().sort_index().items()}
            for (s, sp), g in df.groupby(["source", "split"])
        },
        "classes_missing_in_plantdoc": [lm.codes[i] for i in range(lm.num_classes)
                                        if not ((df["source"] == "plantdoc") & (df["label_index"] == i)).any()],
    }
    report_path = out.with_suffix(".audit.json")
    report_path.write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps({k: v for k, v in report.items() if k != "counts"}, indent=2))
    print(f"manifest -> {out}\naudit    -> {report_path}")


if __name__ == "__main__":
    main()
