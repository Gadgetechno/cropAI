"""Export the calibrated classifier for Android (LiteRT / TFLite) and write model metadata.

  python -m cropcare_ml.export --config configs/train_tomato.yaml --run artifacts/runs/baseline

A PyTorch checkpoint is NOT loadable by Flutter. This converts with ai-edge-torch (Linux recommended)
and writes:
  artifacts/export/<version>/model.tflite        float32, input NHWC [1,224,224,3] ImageNet-normalised,
                                                  output [1,C] calibrated probabilities
  artifacts/export/<version>/model_meta.json      version, labels, threshold, preprocessing, temperature
  artifacts/export/<version>/parity_inputs.npz    fixed image set + reference PyTorch outputs
Then run `python -m cropcare_ml.parity` and copy both files into mobile/assets/models/.
"""

import argparse
import hashlib
import json
import time
from pathlib import Path

import numpy as np
import pandas as pd
import torch
import yaml
from PIL import Image, ImageOps

from cropcare_ml.data import IMAGENET_MEAN, IMAGENET_STD, eval_transform
from cropcare_ml.labels import load_label_map
from cropcare_ml.model import CalibratedClassifier, build_model


class NHWCWrapper(torch.nn.Module):
    """Android image buffers are NHWC; transpose inside the graph so the app doesn't have to."""

    def __init__(self, inner: torch.nn.Module):
        super().__init__()
        self.inner = inner

    def forward(self, x: torch.Tensor) -> torch.Tensor:
        return self.inner(x.permute(0, 3, 1, 2))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", required=True)
    ap.add_argument("--run", required=True)
    ap.add_argument("--parity-images", type=int, default=64)
    args = ap.parse_args()
    cfg = yaml.safe_load(Path(args.config).read_text())
    run = Path(args.run)
    lm = load_label_map(cfg["label_map"], include_rejection=cfg.get("include_rejection", False))
    evaluation = json.loads((run / "evaluation.json").read_text())
    temperature = evaluation["calibration"]["temperature"]
    threshold = evaluation["calibration"]["abstention_threshold"]["threshold"]

    ckpt = torch.load(run / "best.pt", map_location="cpu")
    arch = ckpt.get("arch", cfg["model"]["arch"])
    net = build_model(lm.num_classes, pretrained=False, arch=arch)
    net.load_state_dict(ckpt["state_dict"])
    model = NHWCWrapper(CalibratedClassifier(net, temperature)).eval()

    digest = hashlib.sha256((run / "best.pt").read_bytes()).hexdigest()[:8]
    version = f"{cfg['export']['model_version_prefix']}-{time.strftime('%Y%m%d')}-{digest}"
    out = Path(cfg["export"]["out_dir"]) / version
    out.mkdir(parents=True, exist_ok=True)
    size = cfg["data"]["image_size"]

    # Fixed parity image set (test split, mixed sources), preprocessed exactly once in Python.
    manifest = pd.read_csv(cfg["data"]["manifest"])
    pool = manifest[manifest["split"] == "test"]
    sample = pool.groupby("source", group_keys=False).apply(
        lambda g: g.sample(min(len(g), args.parity_images // max(pool["source"].nunique(), 1)), random_state=0))
    tf = eval_transform(size)
    batch = []
    for p in sample["path"]:
        with Image.open(p) as im:
            batch.append(tf(ImageOps.exif_transpose(im).convert("RGB")).permute(1, 2, 0).numpy())
    x = np.stack(batch).astype(np.float32)
    with torch.no_grad():
        ref = model(torch.from_numpy(x)).numpy()
    np.savez_compressed(out / "parity_inputs.npz", x=x, ref=ref, paths=np.array(sample["path"].tolist()))

    try:
        import ai_edge_torch
        edge = ai_edge_torch.convert(model, (torch.zeros(1, size, size, 3),))
        edge.export(str(out / "model.tflite"))
    except ImportError:
        import shutil
        import onnx2tf
        import onnx2tf.onnx2tf as _o2tf

        onnx_path = out / "model.onnx"
        tf_dir = out / "_tf_saved"
        torch.onnx.export(
            model,
            (torch.zeros(1, size, size, 3),),
            str(onnx_path),
            input_names=["input"],
            output_names=["output"],
            opset_version=18,
            dynamo=False,
        )
        _o2tf.download_test_image_data = lambda *a, **kw: x[:1]
        onnx2tf.convert(
            input_onnx_file_path=str(onnx_path),
            output_folder_path=str(tf_dir),
            keep_nwc_or_nhwc_or_ndhwc_input_names=["input"],
            batch_size=1,
            non_verbose=True,
        )
        tflite_candidates = sorted(tf_dir.glob("*_float32.tflite"))
        if not tflite_candidates:
            raise SystemExit(f"onnx2tf did not produce a float32 .tflite file in {tf_dir}")
        shutil.copyfile(tflite_candidates[0], out / "model.tflite")
        shutil.rmtree(tf_dir, ignore_errors=True)

    meta = {
        "model_version": version,
        "crop_code": lm.crop_code,
        "label_map_version": lm.version,
        "labels": lm.codes,
        "healthy_index": lm.healthy_index,
        "arch": arch,
        "input": {"layout": "NHWC", "size": size, "resize_shorter_to": int(size * 256 / 224), "crop": "center",
                  "mean": list(IMAGENET_MEAN), "std": list(IMAGENET_STD), "dtype": "float32"},
        "output": "calibrated_probabilities",
        "temperature": temperature,
        "abstain_threshold": threshold,
        "abstain_threshold_target_met": evaluation["calibration"]["abstention_threshold"]["target_met"],
        "exported_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "is_placeholder": False,
        "tflite_bytes": (out / "model.tflite").stat().st_size,
    }
    (out / "model_meta.json").write_text(json.dumps(meta, indent=2))
    print(json.dumps(meta, indent=2))
    print(f"\nNext: python -m cropcare_ml.parity --export {out}")


if __name__ == "__main__":
    main()
