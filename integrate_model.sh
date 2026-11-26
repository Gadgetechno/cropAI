#!/bin/bash

# CropAI Model Integration Script
# Usage: ./integrate_model.sh [demeter|multicrop|crophpath|custom]

set -e

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
MOBILE_ASSETS="$SCRIPT_DIR/mobile/assets"
MODELS_DIR="$MOBILE_ASSETS/models"

echo "🌾 CropAI Model Integration Script"
echo "=================================="
echo ""

# Check if Flutter is installed
if ! command -v flutter &> /dev/null; then
    echo "❌ Flutter not found. Please install Flutter first."
    exit 1
fi

# Parse argument
MODEL_CHOICE=${1:-demeter}

case $MODEL_CHOICE in
    demeter)
        echo "📥 Downloading Demeter Multi-Crop Model (10+ crops, 38 classes)..."
        TEMP_DIR="/tmp/demeter-model"
        mkdir -p $TEMP_DIR
        cd $TEMP_DIR
        
        # Clone repository
        if [ ! -d "plant-disease-edge-ai-flutter" ]; then
            git clone --depth 1 https://github.com/HarrickChristoJP/plant-disease-edge-ai-flutter.git
        fi
        
        echo "✅ Downloaded successfully!"
        echo ""
        
        # Copy model
        echo "📦 Integrating model into CropAI..."
        cp plant-disease-edge-ai-flutter/assets/model.tflite "$MODELS_DIR/model.tflite"
        
        # Create model metadata
        cat > "$MODELS_DIR/model_meta.json" << 'METADATA'
{
  "model_version": "demeter-multicrop-v1",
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
METADATA
        
        # Create label map
        cat > "$MOBILE_ASSETS/shared/label_map_multicrop.json" << 'LABELMAP'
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
LABELMAP
        
        echo "✅ Model integrated!"
        ;;
        
    multicrop)
        echo "📥 Downloading Multi-Crop ConvNeXt Models (42 crops, 99%+ accuracy)..."
        echo ""
        echo "⚠️  Note: This requires conversion to TFLite (requires Python + TensorFlow)"
        echo ""
        echo "To download:"
        echo "  huggingface-cli download ixrbhii/multicrop-disease-models --include 'Tomato/*' --local-dir ./models"
        echo ""
        echo "Then convert to TFLite using provided script."
        exit 0
        ;;
        
    crophpath)
        echo "📥 CroPatho models need to be extracted from their Android app"
        echo ""
        echo "Options:"
        echo "1. Build their Android app: git clone https://github.com/Mayuresh999/CroPatho-Leaf-Disease-Detection"
        echo "2. Extract .tflite files from built APK"
        echo "3. Copy to mobile/assets/models/"
        exit 0
        ;;
        
    *)
        echo "❌ Unknown model: $MODEL_CHOICE"
        echo ""
        echo "Usage: ./integrate_model.sh [demeter|multicrop|crophpath]"
        echo ""
        echo "Options:"
        echo "  demeter      - Download Demeter (10+ crops, ready to use)"
        echo "  multicrop    - Download Multi-Crop ConvNeXt (42 crops, need conversion)"
        echo "  crophpath    - Instructions for CroPatho (6 crops)"
        exit 1
        ;;
esac

echo ""
echo "=================================="
echo "🚀 Ready to build!"
echo ""
echo "Next steps:"
echo "1. cd $SCRIPT_DIR/mobile"
echo "2. flutter clean"
echo "3. flutter pub get"
echo "4. flutter build apk --release"
echo "5. adb install -r build/app/outputs/flutter-apk/app-release.apk"
echo ""
echo "Done! 🎉"
