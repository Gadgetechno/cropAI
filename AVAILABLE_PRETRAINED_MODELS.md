# Available Pre-trained Crop Disease Models

## Summary Table

| # | Model Name | Crops | Classes | Format | Size | Accuracy | Mobile | Link | Integration |
|---|-----------|-------|---------|--------|------|----------|--------|------|-------------|
| 1️⃣ | **Demeter (HarrickChristoJP)** | 10+ | 38 | .tflite | ~25MB | 95%+ | ✅ | [GitHub](https://github.com/HarrickChristoJP/plant-disease-edge-ai-flutter) | **1-2 hrs** ⭐ |
| 2️⃣ | **Multi-Crop ConvNeXt (HF)** | **42** | 500+ | .safetensors | ~100MB | 99%+ | ⚠️ | [HF](https://huggingface.co/ixrbhii/multicrop-disease-models) | 2-3 hrs |
| 3️⃣ | **MobileNetV2 Classifier (HF)** | Multi | 38 | PyTorch | Medium | 94%+ | ⚠️ | [HF](https://huggingface.co/rarfileexe/Plant-Disease-Detector) | 2 hrs |
| 4️⃣ | **CroPatho (Mayuresh999)** | 6 | 20-30 | .tflite | ~40MB | 85-100% | ✅ | [GitHub](https://github.com/Mayuresh999/CroPatho-Leaf-Disease-Detection) | 2-3 hrs |
| 5️⃣ | **EfficientNetV2 (HF)** | 19 | 54 | PyTorch | Medium | 96%+ | ⚠️ | [HF](https://huggingface.co/KumarjitC/plantulus-doctor) | 2 hrs |
| 6️⃣ | **NFNet-F1 (HF)** | Multi | - | PyTorch | Large | 97%+ | ❌ | [HF](https://huggingface.co/Arko007/nfnet-f1-plant-disease) | 3 hrs |
| 7️⃣ | **FarmGuard AI (HF)** | Multi | - | PyTorch | - | - | - | [HF](https://huggingface.co/swaggerlish/farmguard-ai-multi-crops-disease) | - |

---

## 🎯 Recommended by Use Case

### For Your Demo (Fastest ⚡)
**→ Use Demeter Model**
- Already `.tflite` (plug-and-play)
- 10+ crops supported
- 95%+ accuracy
- Flutter-based (like your app!)
- Integration: 1-2 hours max

### For Best Accuracy (99%+)
**→ Use Multi-Crop ConvNeXt (Hugging Face)**
- 42 different crops
- State-of-the-art ConvNeXt architecture
- 99%+ accuracy
- Need to convert to TFLite (~30 min conversion)
- Integration: 2-3 hours

### For Custom Training
**→ Train on PlantVillage**
- 54,303 labeled images
- 38 categories, 14 crops
- Use MobileNetV3 (mobile-friendly)
- Full customization
- Training: 2-4 hours depending on GPU

### For Indian Crops Focus
**→ Multi-Crop ConvNeXt or Train Custom**
- Train on: Tomato, Potato, Rice, Corn
- Use Indian agricultural datasets
- Supports local crop varieties

---

## 📋 Detailed Model Info

### 1. Demeter - Plant Disease Edge AI Flutter ⭐ BEST FOR QUICK INTEGRATION

```
GitHub: https://github.com/HarrickChristoJP/plant-disease-edge-ai-flutter
Crops: Apple, Corn, Grape, Potato, Tomato, and more (10+)
Classes: 38 disease/healthy combinations
Model: model.tflite (~25 MB)
Labels: labels.txt (38 classes)
Accuracy: 95%+ on PlantVillage
Integration: Ready to use, just copy model.tflite to your app
```

**Why Best:**
- Already `.tflite` format (no conversion needed)
- Same Flutter framework as your app
- Clear file structure
- Just drop in and rebuild
- **Time to integrate: 1-2 hours**

**How to integrate:**
```bash
git clone https://github.com/HarrickChristoJP/plant-disease-edge-ai-flutter
cp plant-disease-edge-ai-flutter/assets/model.tflite mobile/assets/models/
# Update model_meta.json and rebuild
```

---

### 2. Multi-Crop Disease Models (42 Crops) - BEST ACCURACY ⭐⭐

```
Hugging Face: https://huggingface.co/ixrbhii/multicrop-disease-models
Crops: 42 (Apple, Mango, Cashew, Tomato, Potato, Rice, etc.)
Classes: 500+ total (varies by crop)
Model: ConvNeXt-Small architecture
Format: .safetensors (half-precision, ~100 MB per crop)
Accuracy: 99%+ on test sets
Per-crop models: Available individually on HF
```

**Crops included:**
- Apple, Apricot, Banana, Betel, Bitter Gourd, Black Pepper, Blueberry, Bottle Gourd, Brinjal, Cabbage, Cardamom, Carrot, Cauliflower, Cherry, Chilli, Coconut, Coffee, Cotton, Cowpea, Cucumber, Cumin, Custard Apple, Date Palm, Dragon Fruit, Fenugreek, Fig, Garlic, Ginger, Grape, Groundnut, Guava, Hemp, Jute, Lemon, Lentil, Mango, Mint, Mustard, Okra, Papaya, Pepper, Pomegranate, Potato, Raspberry, Rice, Sesame, Squash, Strawberry, Sugarcane, Sunflower, Tea, Tomato, Turmeric, Wheat...

**How to integrate:**
```bash
# Download for specific crop
huggingface-cli download ixrbhii/multicrop-disease-models --include "Tomato/*"

# Convert from .safetensors to .tflite
python convert_hf_to_tflite.py --model Tomato

# Update model_meta.json and rebuild
```

**Time to integrate: 2-3 hours** (conversion + setup)

---

### 3. CroPatho - 6 Crops, TFLite Ready ⭐

```
GitHub: https://github.com/Mayuresh999/CroPatho-Leaf-Disease-Detection
Crops: 6 (Bell Pepper, Corn, Grapes, Potato, Rice, Wheat)
Classes: 20-30 per crop
Model Format: .tflite (quantized to INT8)
Size: ~40 MB per model
Accuracy: 80-100% per crop
Dataset: PlantVillage + custom
```

**Models available:**
- Grape: 98.28% accuracy
- Bell Pepper: 100% accuracy
- Potato: 89.35% accuracy
- Corn: 85.68% accuracy
- Rice: 91.66% accuracy
- Wheat: 83.51% accuracy

**How to get models:**
1. Clone repo: `git clone https://github.com/Mayuresh999/CroPatho-Leaf-Disease-Detection`
2. Build Android app to extract models from APK
3. Or request from author (open issue on GitHub)

**Time to integrate: 2-3 hours**

---

### 4. MobileNetV2 Plant Disease Detector (38 Classes)

```
Hugging Face: https://huggingface.co/rarfileexe/Plant-Disease-Detector
Classes: 38 disease categories (multi-crop)
Architecture: MobileNetV2 (lightweight)
Format: PyTorch (need to convert to TFLite)
Size: Small (~30 MB)
Accuracy: 94%+
```

**How to integrate:**
```python
# Download model
from huggingface_hub import hf_hub_download
model = hf_hub_download("rarfileexe/Plant-Disease-Detector", "model.pt")

# Convert to TFLite
import torch
import tensorflow as tf
# Convert PyTorch → ONNX → TFLite
```

**Time to integrate: 2 hours** (conversion + setup)

---

### 5. EfficientNetV2 - 19 Plants, 54 Classes

```
Hugging Face: https://huggingface.co/KumarjitC/plantulus-doctor
Plants: 19 different plants
Classes: 54 total (healthy + diseases)
Architecture: EfficientNetV2-B0
Format: PyTorch
Accuracy: 96%+ on combined dataset
Pre-trained on ImageNet
```

**Plants covered:**
Tomato, Potato, Apple, Grape, Cherry, Strawberry, Corn, Pepper, Blueberry, Peach, Raspberry, Orange, Squash, Soy, Sorghum, etc.

**How to integrate:**
1. Download from HF
2. Convert PyTorch to TFLite
3. Update model_meta.json
4. Rebuild

**Time to integrate: 2 hours**

---

## 🔧 Conversion Tools

### PyTorch to TFLite

```python
import torch
import tensorflow as tf
from torch.utils import onnx

# PyTorch → ONNX → TFLite
model_pt = torch.load("model.pt")
torch.onnx.export(model_pt, dummy_input, "model.onnx")

# ONNX → TFLite (using onnx-tf)
from onnx_tf.backend import prepare
import onnx
onnx_model = onnx.load("model.onnx")
tf_rep = prepare(onnx_model)
tf_rep.export_graph("tf_model")

# TensorFlow → TFLite
converter = tf.lite.TFLiteConverter.from_saved_model("tf_model")
converter.optimizations = [tf.lite.Optimize.DEFAULT]
tflite_model = converter.convert()
```

### .safetensors (Hugging Face) to TFLite

```python
from safetensors.torch import load_file
import torch
import tensorflow as tf

# Load from HF .safetensors
weights = load_file("model.safetensors")

# ... (depends on specific model architecture)
# Convert to TFLite using the model's config.json
```

---

## 📊 Detailed Comparison

### By Integration Time
1. **Fastest (1-2 hrs)**: Demeter (already .tflite)
2. **Fast (2 hrs)**: CroPatho, MobileNetV2
3. **Medium (2-3 hrs)**: Multi-Crop ConvNeXt, EfficientNetV2
4. **Slowest**: Custom training

### By Accuracy
1. **Best**: Multi-Crop ConvNeXt (99%+)
2. **Very Good**: EfficientNetV2 (96%+), MobileNetV2 (94%+)
3. **Good**: Demeter (95%+), CroPatho (85-100% per crop)

### By Crop Coverage
1. **Most**: Multi-Crop ConvNeXt (42 crops)
2. **Many**: Demeter (10+ crops)
3. **Specific**: CroPatho (6 crops), others (19 crops)

### By Mobile Readiness
1. **Ready**: Demeter (.tflite), CroPatho (.tflite)
2. **Need conversion**: All HF models (PyTorch/safetensors)

---

## ✅ My Recommendation

### For Your Demo RIGHT NOW (Next 2 hours):
**Use Demeter** ✅
- Zero conversion needed
- Copy one file: `model.tflite`
- Update JSON config
- Rebuild APK
- **Done in 1-2 hours**

### For Production (This Week):
**Use Multi-Crop ConvNeXt** ✅
- 42 crops support
- 99%+ accuracy
- Need 30 min conversion to TFLite
- 2-3 hours total
- Best long-term

### For Maximum Customization (This Month):
**Train on PlantVillage** ✅
- 54,303 images
- 38 classes
- Customize for Indian crops
- 2-4 hours training time
- Full control

---

## 🚀 Next Steps

**Choose one:**
1. ✅ **Use Demeter** → I'll download and integrate in 30 min
2. ✅ **Use Multi-Crop ConvNeXt** → I'll download, convert, and integrate in 1-2 hrs
3. ✅ **Train Custom** → I'll set up training pipeline in 1 hour

Which would you like to do?
