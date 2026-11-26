import numpy as np
import torch
from sklearn.metrics import accuracy_score, confusion_matrix, precision_recall_fscore_support


@torch.no_grad()
def predict_logits(model, loader, device) -> tuple[np.ndarray, np.ndarray]:
    model.eval()
    logits, labels = [], []
    for x, y, _ in loader:
        logits.append(model(x.to(device, non_blocking=True)).float().cpu())
        labels.append(y)
    return torch.cat(logits).numpy(), torch.cat(labels).numpy()


def softmax(logits: np.ndarray, t: float = 1.0) -> np.ndarray:
    z = logits / t
    z = z - z.max(axis=1, keepdims=True)
    e = np.exp(z)
    return e / e.sum(axis=1, keepdims=True)


def classification_report(y_true: np.ndarray, y_pred: np.ndarray, codes: list[str]) -> dict:
    labels = list(range(len(codes)))
    present = sorted(set(y_true.tolist()))
    p, r, f, s = precision_recall_fscore_support(y_true, y_pred, labels=labels, zero_division=0)
    # Macro averages over classes PRESENT in y_true (PlantDoc lacks some classes).
    mp, mr, mf, _ = precision_recall_fscore_support(y_true, y_pred, labels=present, average="macro", zero_division=0)
    return {
        "n": int(len(y_true)),
        "accuracy": float(accuracy_score(y_true, y_pred)),
        "macro_precision": float(mp),
        "macro_recall": float(mr),
        "macro_f1": float(mf),
        "classes_evaluated": [codes[i] for i in present],
        "per_class": {codes[i]: {"precision": float(p[i]), "recall": float(r[i]), "f1": float(f[i]),
                                 "support": int(s[i])} for i in labels},
        "confusion_matrix": confusion_matrix(y_true, y_pred, labels=labels).tolist(),
    }


def expected_calibration_error(probs: np.ndarray, y: np.ndarray, bins: int = 15) -> float:
    conf, pred = probs.max(1), probs.argmax(1)
    edges = np.linspace(0, 1, bins + 1)
    ece = 0.0
    for lo, hi in zip(edges[:-1], edges[1:]):
        m = (conf > lo) & (conf <= hi)
        if m.any():
            ece += m.mean() * abs((pred[m] == y[m]).mean() - conf[m].mean())
    return float(ece)


def fit_temperature(logits: np.ndarray, y: np.ndarray) -> float:
    """Temperature scaling (Guo et al. 2017) fitted by NLL on the validation set."""
    lt, yt = torch.tensor(logits, dtype=torch.float64), torch.tensor(y)
    log_t = torch.zeros(1, dtype=torch.float64, requires_grad=True)
    opt = torch.optim.LBFGS([log_t], lr=0.1, max_iter=200)

    def closure():
        opt.zero_grad()
        loss = torch.nn.functional.cross_entropy(lt / log_t.exp(), yt)
        loss.backward()
        return loss

    opt.step(closure)
    return float(log_t.exp().item())


def risk_coverage(probs: np.ndarray, y: np.ndarray) -> list[dict]:
    conf, correct = probs.max(1), probs.argmax(1) == y
    out = []
    for t in np.round(np.arange(0.30, 0.996, 0.01), 2):
        keep = conf >= t
        out.append({"threshold": float(t), "coverage": float(keep.mean()),
                    "selective_precision": float(correct[keep].mean()) if keep.any() else None})
    return out


def choose_threshold(curve: list[dict], target_precision: float, min_coverage: float) -> dict:
    """Lowest threshold meeting target selective precision (max coverage). Falls back to the
    threshold with best precision subject to min coverage, and flags that the target was not met."""
    ok = [c for c in curve if c["selective_precision"] is not None and c["selective_precision"] >= target_precision]
    if ok:
        best = min(ok, key=lambda c: c["threshold"])
        return {**best, "target_met": True}
    feasible = [c for c in curve if c["selective_precision"] is not None and c["coverage"] >= min_coverage]
    best = max(feasible or curve, key=lambda c: c["selective_precision"] or 0)
    return {**best, "target_met": False}
