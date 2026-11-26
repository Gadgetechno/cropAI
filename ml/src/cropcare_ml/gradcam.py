"""Grad-CAM for MobileNetV3 (last feature block). Produces COARSE attention maps for explanation only;
this is NOT lesion segmentation and must not be presented as disease localisation.

  python -m cropcare_ml.gradcam --config configs/train_tomato.yaml --run artifacts/runs/baseline \
      --images path/a.jpg path/b.jpg   # or --from-manifest plantdoc --n 24
"""

import argparse
from pathlib import Path

import cv2
import numpy as np
import pandas as pd
import torch
import yaml
from PIL import Image

from cropcare_ml.data import eval_transform, IMAGENET_MEAN, IMAGENET_STD
from cropcare_ml.labels import load_label_map
from cropcare_ml.model import build_model


class GradCAM:
    def __init__(self, model: torch.nn.Module, layer: torch.nn.Module):
        self.model, self.acts, self.grads = model.eval(), None, None
        layer.register_forward_hook(lambda _m, _i, o: setattr(self, "acts", o))
        layer.register_full_backward_hook(lambda _m, _gi, go: setattr(self, "grads", go[0]))

    def __call__(self, x: torch.Tensor, class_idx: int | None = None) -> tuple[np.ndarray, int, np.ndarray]:
        x = x.requires_grad_(True)
        logits = self.model(x)
        probs = torch.softmax(logits, 1)[0].detach().numpy()
        idx = int(probs.argmax()) if class_idx is None else class_idx
        self.model.zero_grad()
        logits[0, idx].backward()
        w = self.grads.mean(dim=(2, 3), keepdim=True)
        cam = torch.relu((w * self.acts).sum(1))[0].detach().numpy()
        cam = cam / cam.max() if cam.max() > 0 else cam
        return cam, idx, probs


def overlay(x: torch.Tensor, cam: np.ndarray) -> np.ndarray:
    img = x[0].detach().permute(1, 2, 0).numpy() * IMAGENET_STD + IMAGENET_MEAN
    img = np.clip(img * 255, 0, 255).astype(np.uint8)
    heat = cv2.applyColorMap((cv2.resize(cam, img.shape[:2][::-1]) * 255).astype(np.uint8), cv2.COLORMAP_JET)
    return (0.6 * img + 0.4 * cv2.cvtColor(heat, cv2.COLOR_BGR2RGB)).astype(np.uint8)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", required=True)
    ap.add_argument("--run", required=True)
    ap.add_argument("--images", nargs="*", default=[])
    ap.add_argument("--from-manifest", help="source name to sample test images from")
    ap.add_argument("--n", type=int, default=24)
    args = ap.parse_args()
    cfg = yaml.safe_load(Path(args.config).read_text())
    lm = load_label_map(cfg["label_map"])
    ckpt = torch.load(Path(args.run) / "best.pt", map_location="cpu")
    model = build_model(lm.num_classes, pretrained=False)
    model.load_state_dict(ckpt["state_dict"])
    cam = GradCAM(model, model.features[-1])

    paths = list(args.images)
    if args.from_manifest:
        m = pd.read_csv(cfg["data"]["manifest"])
        sub = m[(m["source"] == args.from_manifest) & (m["split"] == "test")]
        paths += sub.sample(min(args.n, len(sub)), random_state=cfg["seed"])["path"].tolist()

    out = Path(args.run) / "gradcam"
    out.mkdir(exist_ok=True)
    tf = eval_transform(cfg["data"]["image_size"])
    for p in paths:
        with Image.open(p) as im:
            x = tf(im.convert("RGB")).unsqueeze(0)
        heat, idx, probs = cam(x)
        name = f"{Path(p).stem}__{lm.codes[idx]}_{probs[idx]:.2f}.png"
        Image.fromarray(overlay(x, heat)).save(out / name)
    print(f"{len(paths)} Grad-CAM overlays -> {out} (coarse attention, not lesion segmentation)")


if __name__ == "__main__":
    main()
