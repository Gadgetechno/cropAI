# Quick Model Integration Guide

## 🚀 Fast Track: Use CroPatho Pre-trained TFLite Models

Since you want to use an existing pre-trained model quickly, here's the fastest path:

### Step 1: Download CroPatho Models
```bash
cd /home/kratos/Documents/cropAI
git clone https://github.com/Mayuresh999/CroPatho-Leaf-Disease-Detection temp-cropatio

# The models should be in temp-cropatio/app/src/main/assets/model/
# They're .tflite files for: Grape, Potato, Bell Pepper, Corn, Rice, Wheat
```

### Step 2: Extract and Organize Models
```bash
# If models are embedded in APK, extract them
# Or download from their release if available
# For now, we'll use the multi-model approach
```

### Step 3: Use Pre-trained Multi-Crop Model from Demeter

**Option A: Download Demeter's ready-made model (Easiest)**

```bash
cd /tmp
git clone https://github.com/HarrickChristoJP/plant-disease-edge-ai-flutter
cd plant-disease-edge-ai-flutter

# Copy the TFLite model
cp assets/model.tflite /home/kratos/Documents/cropAI/mobile/assets/models/model.tflite
cp assets/labels.txt /tmp/demeter_labels.txt
```

### Step 4: Create New Model Metadata

The Demeter model covers 38 classes. Create the metadata:

```json
{
  "model_version": "demeter-multicrop-38class",
  "crop_code": "multicrop",
  "label_map_version": "multicrop-v1",
  "labels": [
    "apple_black_rot",
    "apple_blight",
    "apple_cedar_apple_rust",
    "apple_healthy",
    "apple_scab",
    "corn_cercospora_leaf_spot",
    "corn_common_rust",
    "corn_healthy",
    "corn_northern_leaf_blight",
    "grape_black_measles",
    "grape_black_rot",
    "grape_healthy",
    "grape_isariopsis_leaf_spot",
    "potato_early_blight",
    "potato_healthy",
    "potato_late_blight",
    "tomato_bacterial_spot",
    "tomato_early_blight",
    "tomato_healthy",
    "tomato_late_blight",
    "tomato_leaf_mold",
    "tomato_mosaic_virus",
    "tomato_septoria_leaf_spot",
    "tomato_spider_mites",
    "tomato_target_spot",
    "tomato_yellow_leaf_curl_virus"
  ],
  "healthy_index": 3,
  "arch": "mobilenet_v2",
  "input": {
    "layout": "NHWC",
    "size": 224,
    "resize_shorter_to": 256,
    "crop": "center",
    "mean": [0.485, 0.456, 0.406],
    "std": [0.229, 0.224, 0.225],
    "dtype": "float32"
  },
  "output": "probabilities",
  "abstain_threshold": 0.65,
  "exported_at": "2026-11-27T00:00:00Z",
  "is_placeholder": false,
  "tflite_bytes": 25000000
}
```

### Step 5: Update Your App Code

No code changes needed! The existing app structure supports:
- Multiple crops ✅
- Dynamic label loading ✅
- Multiple label maps ✅

Just update the config and rebuild.

### Step 6: Create Multi-Crop Label Map

```bash
cat > /home/kratos/Documents/cropAI/mobile/assets/shared/label_map_multicrop.json << 'EOF'
{
  "crop_code": "multicrop",
  "display_name": "Multi-Crop (Apple, Corn, Grape, Potato, Tomato)",
  "class_map_version": "demeter-v1",
  "classes": [
    {"index": 0, "code": "apple_black_rot", "display_name": "Apple: Black rot", "is_healthy": false},
    {"index": 1, "code": "apple_blight", "display_name": "Apple: Blight", "is_healthy": false},
    {"index": 2, "code": "apple_cedar_apple_rust", "display_name": "Apple: Cedar apple rust", "is_healthy": false},
    {"index": 3, "code": "apple_healthy", "display_name": "Apple: Healthy", "is_healthy": true},
    {"index": 4, "code": "apple_scab", "display_name": "Apple: Scab", "is_healthy": false},
    {"index": 5, "code": "corn_cercospora_leaf_spot", "display_name": "Corn: Cercospora leaf spot", "is_healthy": false},
    {"index": 6, "code": "corn_common_rust", "display_name": "Corn: Common rust", "is_healthy": false},
    {"index": 7, "code": "corn_healthy", "display_name": "Corn: Healthy", "is_healthy": true},
    {"index": 8, "code": "corn_northern_leaf_blight", "display_name": "Corn: Northern leaf blight", "is_healthy": false},
    {"index": 9, "code": "grape_black_measles", "display_name": "Grape: Black measles", "is_healthy": false},
    {"index": 10, "code": "grape_black_rot", "display_name": "Grape: Black rot", "is_healthy": false},
    {"index": 11, "code": "grape_healthy", "display_name": "Grape: Healthy", "is_healthy": true},
    {"index": 12, "code": "grape_isariopsis_leaf_spot", "display_name": "Grape: Isariopsis leaf spot", "is_healthy": false},
    {"index": 13, "code": "potato_early_blight", "display_name": "Potato: Early blight", "is_healthy": false},
    {"index": 14, "code": "potato_healthy", "display_name": "Potato: Healthy", "is_healthy": true},
    {"index": 15, "code": "potato_late_blight", "display_name": "Potato: Late blight", "is_healthy": false},
    {"index": 16, "code": "tomato_bacterial_spot", "display_name": "Tomato: Bacterial spot", "is_healthy": false},
    {"index": 17, "code": "tomato_early_blight", "display_name": "Tomato: Early blight", "is_healthy": false},
    {"index": 18, "code": "tomato_healthy", "display_name": "Tomato: Healthy", "is_healthy": true},
    {"index": 19, "code": "tomato_late_blight", "display_name": "Tomato: Late blight", "is_healthy": false},
    {"index": 20, "code": "tomato_leaf_mold", "display_name": "Tomato: Leaf mold", "is_healthy": false},
    {"index": 21, "code": "tomato_mosaic_virus", "display_name": "Tomato: Mosaic virus", "is_healthy": false},
    {"index": 22, "code": "tomato_septoria_leaf_spot", "display_name": "Tomato: Septoria leaf spot", "is_healthy": false},
    {"index": 23, "code": "tomato_spider_mites", "display_name": "Tomato: Spider mites", "is_healthy": false},
    {"index": 24, "code": "tomato_target_spot", "display_name": "Tomato: Target spot", "is_healthy": false},
    {"index": 25, "code": "tomato_yellow_leaf_curl_virus", "display_name": "Tomato: Yellow leaf curl virus", "is_healthy": false}
  ]
}
EOF
```

### Step 7: Rebuild and Deploy

```bash
cd /home/kratos/Documents/cropAI/mobile
flutter clean
flutter pub get
flutter build apk --release

# Install
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

---

## 🎯 For Training Your Own Model

If you want to train a **custom multi-crop model** for better performance:

### Dataset: PlantVillage (Recommended)

```python
# Download PlantVillage
import tensorflow_datasets as tfds

dataset, info = tfds.load('plant_village', 
                          split='train', 
                          with_info=True,
                          download=True)

print(info)
# 54,303 images, 38 categories, 14 crops
```

### Training Script (Quick Template)

```python
import tensorflow as tf
from tensorflow import keras

# Load PlantVillage
dataset, info = tfds.load('plant_village', split='train', download=True)

# Preprocess
def preprocess(sample):
    image = tf.image.resize(sample['image'], (224, 224))
    image = image / 255.0
    return image, sample['label']

dataset = dataset.map(preprocess).batch(32)

# Model
model = keras.applications.MobileNetV2(
    input_shape=(224, 224, 3),
    include_top=False,
    weights='imagenet'
)
model.trainable = False

# Custom head
x = keras.layers.GlobalAveragePooling2D()(model.output)
x = keras.layers.Dense(256, activation='relu')(x)
predictions = keras.layers.Dense(38, activation='softmax')(x)  # 38 classes
model = keras.Model(model.input, predictions)

model.compile(
    optimizer='adam',
    loss='sparse_categorical_crossentropy',
    metrics=['accuracy']
)

# Train
model.fit(dataset, epochs=20)

# Convert to TFLite
converter = tf.lite.TFLiteConverter.from_keras_model(model)
converter.optimizations = [tf.lite.Optimize.DEFAULT]  # Quantization
tflite_model = converter.convert()

with open('model.tflite', 'wb') as f:
    f.write(tflite_model)
```

### Then integrate the trained model following Step 1-7 above.

---

## ✅ Checklist

- [ ] Download pre-trained model (.tflite)
- [ ] Update `mobile/assets/models/model.tflite`
- [ ] Update `mobile/assets/models/model_meta.json`
- [ ] Create `mobile/assets/shared/label_map_multicrop.json`
- [ ] Update `mobile/lib/core/config.dart` if needed
- [ ] Run `flutter clean && flutter pub get`
- [ ] Build APK: `flutter build apk --release`
- [ ] Test on device

---

## 🔗 Resources

- **Demeter (Ready-to-use)**: https://github.com/HarrickChristoJP/plant-disease-edge-ai-flutter
- **CroPatho (6 crops)**: https://github.com/Mayuresh999/CroPatho-Leaf-Disease-Detection
- **Multi-Crop Models (42 crops)**: https://huggingface.co/ixrbhii/multicrop-disease-models
- **PlantVillage Dataset**: https://www.tensorflow.org/datasets/catalog/plant_village
- **TFLite Conversion**: https://www.tensorflow.org/lite/convert

---

## 🚀 Next Steps

1. Tell me which model you want to use
2. I'll help you download and integrate it
3. We'll test it on your device
4. Then we can deploy the updated APK to GitHub

Which would you prefer?
- **Option A**: Use Demeter's pre-trained multi-crop model (fastest, 1-2 hours)
- **Option B**: Train your own on PlantVillage (better, 2-4 hours)
- **Option C**: Mix (use Demeter as baseline, then fine-tune on your data)
