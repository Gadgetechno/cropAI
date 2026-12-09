"""Transfer-learning MobileNetV3-Large on the audited manifest.

  python -m cropcare_ml.train --config configs/train_tomato.yaml --run-name baseline

Outputs to artifacts/runs/<run-name>/: best.pt, history.json, environment.json.
"""

import argparse
import json
import platform
import random
import time
from pathlib import Path

import numpy as np
import pandas as pd
import torch
import yaml
from torch import nn
from torch.utils.data import DataLoader
from tqdm import tqdm

from cropcare_ml.data import ManifestDataset, eval_transform, select, train_transform
from cropcare_ml.labels import load_label_map
from cropcare_ml.metrics import classification_report, predict_logits
from cropcare_ml.model import build_model, set_backbone_trainable


def seed_everything(seed: int) -> None:
    random.seed(seed)
    np.random.seed(seed)
    torch.manual_seed(seed)
    torch.cuda.manual_seed_all(seed)


def environment() -> dict:
    env = {"python": platform.python_version(), "torch": torch.__version__, "platform": platform.platform(),
           "cuda_available": torch.cuda.is_available()}
    try:
        import torchvision

        env["torchvision"] = torchvision.__version__
    except ImportError:
        pass
    if torch.cuda.is_available():
        env.update(cuda=torch.version.cuda, cudnn=torch.backends.cudnn.version(),
                   gpu=torch.cuda.get_device_name(0))
    return env


def class_weights(labels: list[int], n: int, mode: str) -> torch.Tensor | None:
    if mode == "none":
        return None
    counts = np.bincount(labels, minlength=n).astype(float)
    counts[counts == 0] = 1.0
    w = 1.0 / counts if mode == "inverse" else 1.0 / np.sqrt(counts)
    return torch.tensor(w / w.mean(), dtype=torch.float32)


def run_epoch(model, loader, criterion, optimizer, scaler, device, amp: bool) -> float:
    model.train()
    total, n = 0.0, 0
    for x, y, _ in tqdm(loader, leave=False):
        x, y = x.to(device, non_blocking=True), y.to(device, non_blocking=True)
        optimizer.zero_grad(set_to_none=True)
        with torch.autocast(device_type=device.type, enabled=amp and device.type == "cuda"):
            loss = criterion(model(x), y)
        scaler.scale(loss).backward()
        scaler.step(optimizer)
        scaler.update()
        total += loss.item() * len(y)
        n += len(y)
    return total / max(n, 1)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", required=True)
    ap.add_argument("--run-name", default=time.strftime("run-%Y%m%d-%H%M%S"))
    args = ap.parse_args()
    cfg = yaml.safe_load(Path(args.config).read_text())
    seed_everything(cfg["seed"])

    lm = load_label_map(cfg["label_map"], include_rejection=cfg.get("include_rejection", False))
    manifest = pd.read_csv(cfg["data"]["manifest"])
    sources = cfg["data"]["train_sources"] + cfg["data"].get("finetune_sources", [])
    train_df, val_df = select(manifest, sources, "train"), select(manifest, sources, "val")
    if train_df.empty or val_df.empty:
        raise SystemExit("empty train/val split; run the audit first")

    size, tc = cfg["data"]["image_size"], cfg["train"]
    dl_kw = dict(batch_size=tc["batch_size"], num_workers=cfg["data"]["num_workers"], pin_memory=True)
    sampler = None
    if tc.get("balanced_sampling", False):
        lbls = np.asarray(train_df["label_index"].tolist(), dtype=int)
        counts = np.bincount(lbls, minlength=lm.num_classes).astype(float)
        counts[counts == 0] = 1.0
        sample_weights = torch.tensor([1.0 / counts[y] for y in lbls], dtype=torch.double)
        sampler = torch.utils.data.WeightedRandomSampler(sample_weights, num_samples=len(train_df), replacement=True)
    train_dl = DataLoader(
        ManifestDataset(train_df, train_transform(size)),
        shuffle=(sampler is None),
        sampler=sampler,
        drop_last=(len(train_df) % tc["batch_size"] == 1),
        **dl_kw,
    )
    val_dl = DataLoader(ManifestDataset(val_df, eval_transform(size)), shuffle=False, **dl_kw)

    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    model = build_model(
        lm.num_classes,
        cfg["model"]["pretrained"],
        cfg["model"]["dropout"],
        arch=cfg["model"]["arch"],
    ).to(device)
    w = class_weights(train_df["label_index"].tolist(), lm.num_classes, tc["class_weighting"])
    criterion = nn.CrossEntropyLoss(weight=w.to(device) if w is not None else None,
                                    label_smoothing=tc["label_smoothing"])
    scaler = torch.cuda.amp.GradScaler(enabled=tc["amp"] and device.type == "cuda")

    out = Path("artifacts/runs") / args.run_name
    out.mkdir(parents=True, exist_ok=True)
    (out / "environment.json").write_text(json.dumps(environment(), indent=2))
    (out / "config.yaml").write_text(yaml.safe_dump(cfg))

    history, best_f1, patience = [], -1.0, 0
    phases = [("head", tc["epochs_head"], tc["lr_head"], False), ("full", tc["epochs_full"], tc["lr_full"], True)]
    for phase, epochs, lr, full in phases:
        set_backbone_trainable(model, full)
        params = [p for p in model.parameters() if p.requires_grad]
        optimizer = torch.optim.AdamW(params, lr=lr, weight_decay=tc["weight_decay"])
        sched = torch.optim.lr_scheduler.CosineAnnealingLR(optimizer, T_max=max(epochs, 1))
        for epoch in range(epochs):
            loss = run_epoch(model, train_dl, criterion, optimizer, scaler, device, tc["amp"])
            sched.step()
            logits, y = predict_logits(model, val_dl, device)
            rep = classification_report(y, logits.argmax(1), lm.codes)
            rec = {"phase": phase, "epoch": epoch, "train_loss": loss, "val_accuracy": rep["accuracy"],
                   "val_macro_f1": rep["macro_f1"]}
            history.append(rec)
            print(json.dumps(rec))
            if rep["macro_f1"] > best_f1:
                best_f1, patience = rep["macro_f1"], 0
                torch.save({"state_dict": model.state_dict(), "label_codes": lm.codes, "label_map_version": lm.version,
                            "arch": cfg["model"]["arch"], "image_size": size, "config": cfg}, out / "best.pt")
            elif full:
                patience += 1
                if patience >= tc["early_stop_patience"]:
                    print("early stopping")
                    break
    (out / "history.json").write_text(json.dumps(history, indent=2))
    print(f"best val macro-F1 {best_f1:.4f} -> {out / 'best.pt'}")


if __name__ == "__main__":
    main()
