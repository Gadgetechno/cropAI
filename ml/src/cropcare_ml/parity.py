"""Verify Python (PyTorch) vs LiteRT outputs on the fixed parity set, measure CPU latency, and write the
on-device parity bundle used by the app's "Model check" screen.

  python -m cropcare_ml.parity --export artifacts/export/<version>

Pass criteria (justify any change in the report): top-1 agreement == 100%, max |dp| <= 1e-3 (float32).

On-device check: <export>/parity/ holds a few ORIGINAL image files plus expected.json with the PyTorch
probabilities computed through the Python preprocessing. Copy that folder to mobile/assets/models/parity/.
The app runs the same files through its own Dart preprocessing + LiteRT, so this checks the whole pipeline
(resize/crop/normalise included). Tolerance there is looser because resize kernels differ slightly.
"""

import argparse
import json
import shutil
import time
from pathlib import Path

import numpy as np


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--export", required=True)
    ap.add_argument("--atol", type=float, default=1e-3)
    ap.add_argument("--device-images", type=int, default=8)
    ap.add_argument("--device-tolerance", type=float, default=0.05)
    args = ap.parse_args()
    out = Path(args.export)
    data = np.load(out / "parity_inputs.npz")
    x, ref, paths = data["x"], data["ref"], data["paths"]

    try:
        from ai_edge_litert.interpreter import Interpreter
    except ImportError:
        from tensorflow.lite.python.interpreter import Interpreter  # type: ignore
    interp = Interpreter(model_path=str(out / "model.tflite"), num_threads=4)
    interp.allocate_tensors()
    inp, outp = interp.get_input_details()[0], interp.get_output_details()[0]

    preds, times = [], []
    for i in range(len(x)):
        interp.set_tensor(inp["index"], x[i:i + 1])
        t0 = time.perf_counter()
        interp.invoke()
        times.append((time.perf_counter() - t0) * 1000)
        preds.append(interp.get_tensor(outp["index"])[0])
    lite = np.stack(preds)
    warm = times[1:] or times

    report = {
        "n": int(len(x)),
        "top1_agreement": float((lite.argmax(1) == ref.argmax(1)).mean()),
        "max_abs_prob_diff": float(np.abs(lite - ref).max()),
        "mean_abs_prob_diff": float(np.abs(lite - ref).mean()),
        "host_cpu_latency_ms_p50": float(np.percentile(warm, 50)),
        "host_cpu_latency_ms_p95": float(np.percentile(warm, 95)),
        "tflite_size_mb": round((out / "model.tflite").stat().st_size / 1e6, 2),
        "note": "Host CPU latency only. Measure on-device latency on the target phone separately.",
    }
    report["passed"] = report["top1_agreement"] == 1.0 and report["max_abs_prob_diff"] <= args.atol
    (out / "parity_report.json").write_text(json.dumps(report, indent=2))

    bundle = out / "parity"
    bundle.mkdir(exist_ok=True)
    images = []
    for i in range(min(args.device_images, len(paths))):
        src = Path(str(paths[i]))
        name = f"{i:02d}{src.suffix.lower()}"
        shutil.copyfile(src, bundle / name)  # original bytes: the app does its own decode + preprocessing
        images.append({"file": name, "probs": [float(v) for v in ref[i]]})
    (bundle / "expected.json").write_text(json.dumps({"tolerance": args.device_tolerance, "images": images}, indent=2))

    print(json.dumps(report, indent=2))
    print(f"device parity bundle -> {bundle} (copy to mobile/assets/models/parity/)")
    if not report["passed"]:
        raise SystemExit("PARITY FAILED - do not ship this model")


if __name__ == "__main__":
    main()
