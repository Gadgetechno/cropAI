"""Verify GPU visibility and record software versions (Linux + NVIDIA setup step)."""

import json
import platform

import torch
import torchvision

info = {
    "python": platform.python_version(),
    "torch": torch.__version__,
    "torchvision": torchvision.__version__,
    "cuda_available": torch.cuda.is_available(),
    "cuda_version": torch.version.cuda,
    "cudnn": torch.backends.cudnn.version() if torch.cuda.is_available() else None,
    "gpus": [torch.cuda.get_device_name(i) for i in range(torch.cuda.device_count())],
}
print(json.dumps(info, indent=2))
if info["cuda_available"]:
    x = torch.randn(1024, 1024, device="cuda")
    print("matmul ok:", float((x @ x).sum().item()) != 0.0)
