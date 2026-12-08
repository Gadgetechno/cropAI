"""Datasets and transforms. Preprocessing here MUST match the mobile app (see docs/model_card.md):
resize shorter side to 256 (bilinear) -> center crop 224 -> RGB float /255 -> ImageNet mean/std, NCHW.
"""

import pandas as pd
import torch
from PIL import Image, ImageOps
from torch.utils.data import Dataset
from torchvision import transforms as T

IMAGENET_MEAN = (0.485, 0.456, 0.406)
IMAGENET_STD = (0.229, 0.224, 0.225)


def eval_transform(size: int = 224) -> T.Compose:
    return T.Compose([
        T.Resize(int(size * 256 / 224), interpolation=T.InterpolationMode.BILINEAR),
        T.CenterCrop(size),
        T.ToTensor(),
        T.Normalize(IMAGENET_MEAN, IMAGENET_STD),
    ])


def train_transform(size: int = 224) -> T.Compose:
    # Field-robustness oriented: background/scale/lighting/blur variation. Applied on the fly only.
    return T.Compose([
        T.RandomResizedCrop(size, scale=(0.5, 1.0), ratio=(0.75, 1.33)),
        T.RandomHorizontalFlip(),
        T.RandomVerticalFlip(),
        T.RandomRotation(20),
        T.ColorJitter(brightness=0.35, contrast=0.35, saturation=0.3, hue=0.04),
        T.RandomApply([T.GaussianBlur(5, sigma=(0.1, 2.0))], p=0.25),
        T.RandomGrayscale(p=0.02),
        T.ToTensor(),
        T.Normalize(IMAGENET_MEAN, IMAGENET_STD),
        T.RandomErasing(p=0.2, scale=(0.02, 0.12)),
    ])


class ManifestDataset(Dataset):
    def __init__(self, df: pd.DataFrame, transform):
        self.paths = df["path"].tolist()
        self.labels = df["label_index"].astype(int).tolist()
        self.transform = transform

    def __len__(self) -> int:
        return len(self.paths)

    def __getitem__(self, i: int):
        with Image.open(self.paths[i]) as im:
            img = ImageOps.exif_transpose(im).convert("RGB")
        return self.transform(img), torch.tensor(self.labels[i]), i


def select(manifest: pd.DataFrame, sources: list[str], split: str) -> pd.DataFrame:
    return manifest[(manifest["source"].isin(sources)) & (manifest["split"] == split)].reset_index(drop=True)
