"""Lightweight tests that run without a GPU or datasets (torch + numpy + sklearn needed)."""

from pathlib import Path

import numpy as np

from cropcare_ml.labels import load_label_map
from cropcare_ml.metrics import choose_threshold, classification_report, expected_calibration_error, fit_temperature, risk_coverage, softmax

LM = Path(__file__).resolve().parents[2] / "shared" / "label_map_tomato.json"


def test_label_map_aliases():
    lm = load_label_map(LM)
    assert lm.num_classes == 10
    assert lm.index_for("plantvillage", "Tomato___Late_blight") == lm.codes.index("tomato_late_blight")
    assert lm.index_for("plantvillage", "Tomato_Late_blight") == lm.codes.index("tomato_late_blight")
    assert lm.index_for("plantdoc", "Tomato leaf late blight") == lm.codes.index("tomato_late_blight")
    assert lm.index_for("plantdoc", "Potato leaf") is None
    assert lm.codes[lm.healthy_index] == "tomato_healthy"


def test_macro_metrics_only_over_present_classes():
    codes = [f"c{i}" for i in range(4)]
    y = np.array([0, 0, 1, 1])
    rep = classification_report(y, np.array([0, 0, 1, 0]), codes)
    assert rep["classes_evaluated"] == ["c0", "c1"]
    assert abs(rep["accuracy"] - 0.75) < 1e-9


def test_temperature_reduces_overconfidence():
    rng = np.random.default_rng(0)
    y = rng.integers(0, 3, 2000)
    logits = rng.normal(0, 1, (2000, 3))
    logits[np.arange(2000), y] += 1.0
    logits *= 6  # overconfident
    t = fit_temperature(logits, y)
    assert t > 1.5
    assert expected_calibration_error(softmax(logits, t), y) < expected_calibration_error(softmax(logits), y)


def test_threshold_selection():
    probs = np.array([[0.9, 0.1], [0.8, 0.2], [0.55, 0.45], [0.6, 0.4]])
    y = np.array([0, 0, 1, 1])
    chosen = choose_threshold(risk_coverage(probs, y), 0.99, 0.3)
    assert chosen["target_met"] and chosen["threshold"] > 0.6
