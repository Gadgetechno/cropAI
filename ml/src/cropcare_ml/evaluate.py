"""Evaluate a checkpoint: calibration, abstention threshold, and SEPARATE controlled vs field reports.

  python -m cropcare_ml.evaluate --config configs/train_tomato.yaml --run artifacts/runs/baseline

Writes <run>/evaluation.json, confusion matrix PNGs, risk-coverage plot and a misclassification CSV
for error analysis. Temperature and threshold are fitted on the VALIDATION split only.
"""

import argparse
import json
from pathlib import Path

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402
import numpy as np  # noqa: E402
import pandas as pd  # noqa: E402
import seaborn as sns  # noqa: E402
import torch  # noqa: E402
import yaml  # noqa: E402
from torch.utils.data import DataLoader  # noqa: E402

from cropcare_ml.data import ManifestDataset, eval_transform, select  # noqa: E402
from cropcare_ml.labels import load_label_map  # noqa: E402
from cropcare_ml.metrics import (  # noqa: E402
    choose_threshold, classification_report, expected_calibration_error, fit_temperature, predict_logits,
    risk_coverage, softmax,
)
from cropcare_ml.model import build_model  # noqa: E402


def plot_cm(cm, codes, title, path):
    cm = np.asarray(cm, dtype=float)
    norm = cm / np.clip(cm.sum(1, keepdims=True), 1, None)
    plt.figure(figsize=(10, 8))
    short = [c.replace("tomato_", "") for c in codes]
    sns.heatmap(norm, annot=cm.astype(int), fmt="d", xticklabels=short, yticklabels=short, cmap="Greens", vmin=0, vmax=1)
    plt.title(title)
    plt.xlabel("predicted")
    plt.ylabel("true")
    plt.tight_layout()
    plt.savefig(path, dpi=150)
    plt.close()


def selective(probs, y, threshold):
    keep = probs.max(1) >= threshold
    return {"threshold": threshold, "coverage": float(keep.mean()),
            "selective_accuracy": float((probs.argmax(1)[keep] == y[keep]).mean()) if keep.any() else None,
            "abstained": int((~keep).sum())}


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", required=True)
    ap.add_argument("--run", required=True)
    args = ap.parse_args()
    cfg = yaml.safe_load(Path(args.config).read_text())
    run = Path(args.run)
    lm = load_label_map(cfg["label_map"], include_rejection=cfg.get("include_rejection", False))
    ckpt = torch.load(run / "best.pt", map_location="cpu")
    if ckpt["label_codes"] != lm.codes:
        raise SystemExit("checkpoint label order does not match label map")

    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    model = build_model(lm.num_classes, pretrained=False, arch=ckpt.get("arch", cfg["model"]["arch"]))
    model.load_state_dict(ckpt["state_dict"])
    model.to(device)

    manifest = pd.read_csv(cfg["data"]["manifest"])
    size = cfg["data"]["image_size"]
    train_sources = cfg["data"]["train_sources"] + cfg["data"].get("finetune_sources", [])

    def run_split(df):
        dl = DataLoader(ManifestDataset(df, eval_transform(size)), batch_size=128, num_workers=cfg["data"]["num_workers"])
        return predict_logits(model, dl, device)

    val_logits, val_y = run_split(select(manifest, train_sources, "val"))
    temperature = fit_temperature(val_logits, val_y)
    val_probs = softmax(val_logits, temperature)
    curve = risk_coverage(val_probs, val_y)
    cal = cfg["calibration"]
    chosen = choose_threshold(curve, cal["target_selective_precision"], cal["min_coverage"])

    report = {
        "checkpoint": str(run / "best.pt"),
        "label_map_version": lm.version,
        "calibration": {
            "temperature": temperature,
            "val_ece_before": expected_calibration_error(softmax(val_logits), val_y),
            "val_ece_after": expected_calibration_error(val_probs, val_y),
            "abstention_threshold": chosen,
            "risk_coverage_val": curve,
        },
        "test_sets": {},
    }

    errors = []
    for name, src in (("plantvillage_test", ["plantvillage"]), ("plantdoc_test", ["plantdoc"]), ("field_test", ["field"])):
        df = select(manifest, src, "test")
        if df.empty:
            continue
        logits, y = run_split(df)
        probs = softmax(logits, temperature)
        rep = classification_report(y, probs.argmax(1), lm.codes)
        rep["ece"] = expected_calibration_error(probs, y)
        rep["selective"] = selective(probs, y, chosen["threshold"])
        report["test_sets"][name] = rep
        plot_cm(rep["confusion_matrix"], lm.codes, f"{name} (n={rep['n']})", run / f"confusion_{name}.png")
        pred = probs.argmax(1)
        for i in np.where(pred != y)[0]:
            errors.append({"set": name, "path": df.loc[i, "path"], "true": lm.codes[y[i]], "pred": lm.codes[pred[i]],
                           "confidence": float(probs[i].max()), "abstained": bool(probs[i].max() < chosen["threshold"])})

    pd.DataFrame(errors).to_csv(run / "misclassifications.csv", index=False)
    plt.figure(figsize=(6, 4))
    pts = [c for c in curve if c["selective_precision"] is not None]
    plt.plot([c["coverage"] for c in pts], [c["selective_precision"] for c in pts])
    plt.scatter([chosen["coverage"]], [chosen["selective_precision"]], color="red", zorder=3)
    plt.xlabel("coverage")
    plt.ylabel("selective precision")
    plt.title(f"Validation risk-coverage (T={temperature:.2f})")
    plt.tight_layout()
    plt.savefig(run / "risk_coverage_val.png", dpi=150)
    plt.close()

    (run / "evaluation.json").write_text(json.dumps(report, indent=2))
    summary = {k: {m: v[m] for m in ("n", "accuracy", "macro_f1", "ece")} | {"coverage": v["selective"]["coverage"]}
               for k, v in report["test_sets"].items()}
    print(json.dumps({"temperature": temperature, "threshold": chosen, "tests": summary}, indent=2))


if __name__ == "__main__":
    main()
