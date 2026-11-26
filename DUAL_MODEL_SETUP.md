# Dual Model Setup: Demeter + ConvNeXt

Your CropAI app now supports **switching between two powerful models**!

## 🎯 What You Have

### 1. **Demeter Model** ✅ (Already Integrated)
- **File**: `mobile/assets/models/model_demeter.tflite` (26 MB)
- **Crops**: Apple, Corn, Grape, Potato, Tomato (10+)
- **Classes**: 38 disease categories
- **Accuracy**: 95%+
- **Status**: Ready to use immediately

### 2. **ConvNeXt Model** 🔄 (Ready for Integration)
- **Status**: Metadata prepared, awaiting model download
- **Crops**: 42 different crops (best coverage)
- **Classes**: 500+ total (varies by crop)
- **Accuracy**: 99%+
- **Source**: https://huggingface.co/ixrbhii/multicrop-disease-models

---

## 📱 How to Use in App

### Switch Models
1. Open CropAI app
2. Tap the **tuning icon** (🔧) in the top-right of home screen
3. Select between:
   - **Demeter (Multi-Crop)** - Faster, good accuracy
   - **ConvNeXt (Premium)** - Best accuracy, more crops
4. Done! Selection is saved

### Models cache on first use - switching is instant after that.

---

## 🚀 To Complete ConvNeXt Integration

### Step 1: Download Model (Linux/Mac)
```bash
# Install Hugging Face CLI if not already installed
pip install huggingface-hub

# Download for one crop (or multiple)
huggingface-cli download ixrbhii/multicrop-disease-models \
  --include "Tomato/*" \
  --local-dir ./hf-models

# Or download multiple crops:
# huggingface-cli download ixrbhii/multicrop-disease-models \
#   --include "Tomato/*" "Potato/*" "Apple/*" "Corn/*" \
#   --local-dir ./hf-models
```

### Step 2: Convert to TFLite (Python)

```python
# install dependencies
pip install torch safetensors tensorflow onnx onnx-tf

# See convert_to_tflite_convnext.py script below
python3 convert_to_tflite_convnext.py
```

**Script: `convert_to_tflite_convnext.py`**
```python
import json
import torch
import tensorflow as tf
from safetensors.torch import load_file
import timm
from PIL import Image
import numpy as np

# Configuration
CROP = "Tomato"  # Change to other crop
HF_MODELS_DIR = "./hf-models"
OUTPUT_DIR = "./mobile/assets/models"

print(f"📥 Loading ConvNeXt {CROP} model...")

# Load config
with open(f"{HF_MODELS_DIR}/{CROP}/config.json") as f:
    config = json.load(f)

# Create model
model = timm.create_model(
    config["arch"],
    pretrained=False,
    num_classes=len(config["classes"])
)

# Load weights from safetensors
weights = load_file(f"{HF_MODELS_DIR}/{CROP}/model.safetensors")
weights_fp32 = {k: v.float() for k, v in weights.items()}
model.load_state_dict(weights_fp32)
model.eval()

# Convert to ONNX
print("🔄 Converting to ONNX...")
dummy_input = torch.randn(1, 3, 224, 224)
torch.onnx.export(
    model,
    dummy_input,
    f"{OUTPUT_DIR}/model_convnext_temp.onnx",
    input_names=["input"],
    output_names=["output"],
    opset_version=12
)

# Convert ONNX to TFLite
print("🔄 Converting ONNX to TFLite...")
import onnx
from onnx_tf.backend import prepare

onnx_model = onnx.load(f"{OUTPUT_DIR}/model_convnext_temp.onnx")
tf_rep = prepare(onnx_model)
tf_rep.export_graph(f"{OUTPUT_DIR}/model_convnext_tf")

# Convert SavedModel to TFLite
print("🔄 Converting SavedModel to TFLite...")
converter = tf.lite.TFLiteConverter.from_saved_model(
    f"{OUTPUT_DIR}/model_convnext_tf"
)
converter.optimizations = [tf.lite.Optimize.DEFAULT]
converter.target_spec.supported_ops = [
    tf.lite.OpsSet.TFLITE_BUILTINS,
    tf.lite.OpsSet.SELECT_TF_OPS
]
converter.target_spec.supported_types = [tf.float16]

tflite_model = converter.convert()

# Save TFLite model
print("💾 Saving TFLite model...")
with open(f"{OUTPUT_DIR}/model_convnext.tflite", "wb") as f:
    f.write(tflite_model)

print("✅ Done! Model saved to model_convnext.tflite")

# Cleanup
import os
os.remove(f"{OUTPUT_DIR}/model_convnext_temp.onnx")
import shutil
shutil.rmtree(f"{OUTPUT_DIR}/model_convnext_tf", ignore_errors=True)
```

### Step 3: Verify Integration

```bash
# Check both models are present
ls -lh mobile/assets/models/model_*.tflite
ls -lh mobile/assets/models/model_meta_*.json

# Should show:
# model_demeter.tflite (26 MB)
# model_meta_demeter.json
# model_convnext.tflite (100 MB) <- once converted
# model_meta_convnext.json
```

### Step 4: Rebuild APK

```bash
cd mobile
flutter clean
flutter pub get
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

---

## 🔄 Architecture

The app now uses a **model loader system**:

```dart
// File: mobile/lib/app/model_loader.dart

// User selects model
selectedModelProvider  // Saves choice to SharedPreferences

// Metadata for each model
modelMetadataProvider  // Name, crops, description, file paths

// When app loads, it uses the selected model's metadata
// model.tflite and model_meta.json are symlinked/copied based on selection
```

**Model Selection UI:**
- Route: `/models`
- Shows both available models
- User can switch instantly
- Selection persists across app restarts

---

## 📊 Model Comparison (In Your App)

| Aspect | Demeter | ConvNeXt |
|--------|---------|----------|
| Status | ✅ Ready | 🔄 Awaiting conversion |
| File Size | 26 MB | 100 MB |
| Crops | 10+ | 42 |
| Classes | 38 | 500+ |
| Accuracy | 95%+ | 99%+ |
| Speed | Fast | Slightly slower |
| Best For | Quick demo | Production |

---

## 🎯 Next Steps

1. **Build & Test Current Version**
   ```bash
   cd mobile
   flutter build apk --release
   adb install -r build/app/outputs/flutter-apk/app-release.apk
   ```
   - Should work with Demeter model
   - Tap tuning icon to see model selection screen

2. **Then Download & Convert ConvNeXt**
   - Follow conversion steps above
   - Rebuild APK
   - Switch models in app to test

3. **Train Custom Model (Optional)**
   - Use PlantVillage dataset
   - Follow ML pipeline in `/ml` folder
   - Export as TFLite
   - Add to this dual-model system

---

## 💡 Tips

### To add more crops to ConvNeXt:

Download multiple crops:
```bash
huggingface-cli download ixrbhii/multicrop-disease-models \
  --include "Tomato/*" "Potato/*" "Apple/*" "Grape/*" "Corn/*" \
  --local-dir ./hf-models
```

Then create a **unified model** by merging outputs, or just convert them separately and let users pick which crop's model to use.

### Model Size Optimization:

If 100MB is too large, you can:
1. Use quantization (INT8) → reduces to ~50-60MB
2. Use only specific crops' models → ~100MB per crop
3. Use Demeter's smaller model for initial release

---

## 🚀 Final Command to Get Running

```bash
# 1. Build with Demeter (current, working)
cd /home/kratos/Documents/cropAI/mobile
flutter clean && flutter pub get
flutter build apk --release

# 2. Install
adb uninstall org.cropcare.cropcare 2>/dev/null || true
adb install build/app/outputs/flutter-apk/app-release.apk

# 3. Run
adb shell am start -n org.cropcare.cropcare/.MainActivity

# 4. In app: tap tuning icon → model selection screen
```

---

## 📝 Files Added/Modified

- ✅ `mobile/lib/app/model_loader.dart` - Model selection logic
- ✅ `mobile/lib/screens/model_selection_screen.dart` - UI for model switching
- ✅ `mobile/assets/models/model_meta_convnext.json` - ConvNeXt metadata
- ✅ `mobile/lib/app/router.dart` - Added `/models` route
- ✅ `mobile/lib/screens/home_screen.dart` - Added tuning icon button

---

## ❓ FAQ

**Q: Can I use both models simultaneously?**  
A: Currently no - switch between them. Future: parallel models for comparison.

**Q: What happens if ConvNeXt model file is missing?**  
A: App will show error on that model selection. Use Demeter instead.

**Q: How do I test locally without converting?**  
A: Just use Demeter now. It's fully functional!

**Q: Can I add more than 2 models?**  
A: Yes! Add entries to `modelMetadataProvider` and add model files to assets.

---

Done! Your app now has **dual-model switching capability** 🎉
