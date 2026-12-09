from pathlib import Path

import pandas as pd
from PIL import Image

from cropcare_ml.data import ManifestDataset, eval_transform
from cropcare_ml.labels import load_label_map


def test_label_map_include_rejection():
    path = Path(__file__).resolve().parents[2] / "shared" / "label_map_tomato.json"
    lm10 = load_label_map(path, include_rejection=False)
    assert lm10.num_classes == 10
    assert lm10.rejection_index is None

    lm11 = load_label_map(path, include_rejection=True)
    assert lm11.num_classes == 11
    assert lm11.rejection_index == 10
    assert lm11.codes[10] == "not_a_tomato_leaf"


def test_label_map_plantdoc_25_classes():
    path = Path(__file__).resolve().parents[2] / "shared" / "label_map_plantdoc.json"
    lm25 = load_label_map(path, include_rejection=False)
    assert lm25.num_classes == 25
    assert lm25.crop_code == "plantdoc"
    assert "apple_healthy" in lm25.codes
    assert "tomato_early_blight" in lm25.codes


def test_manifest_dataset_applies_exif_orientation(tmp_path):
    # Create a 40x20 image (top red, bottom blue) saved as 20x40 with EXIF orientation 6 (90 deg CW).
    raw = Image.new("RGB", (20, 40), (255, 0, 0))
    for y in range(40):
        for x in range(10, 20):
            raw.putpixel((x, y), (0, 0, 255))
    exif = Image.Exif()
    exif[274] = 6  # Orientation = Rotate 90 CW -> visual width 40, height 20, right side was top (blue/red rotated)
    img_path = tmp_path / "rotated.jpg"
    raw.save(img_path, exif=exif)

    df = pd.DataFrame([{"path": str(img_path), "label_index": 0}])
    ds = ManifestDataset(df, eval_transform(size=224))
    tensor, label, _ = ds[0]
    assert tuple(tensor.shape) == (3, 224, 224)
    assert int(label) == 0
    # After 90 CW rotation, right half (x >= 10 before rotate -> bottom half after 270CW? Wait: 90 CW moves x=19 to bottom y!).
    # Verify bottom center pixel is bluer than top center pixel after exif_transpose.
    top_blue = float(tensor[2, 10, 112])
    bottom_blue = float(tensor[2, 210, 112])
    assert bottom_blue > top_blue
