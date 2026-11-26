# CropCare AI

**AI-Based Crop Disease Detection and Early Warning System**

CropCare AI is a full-stack agricultural decision-support system combining **offline on-device leaf disease classification** (TensorFlow Lite / MobileNetV3-Large), **live weather-driven disease risk forecasting** (Open-Meteo + rule-based epidemiological baseline), **early-warning alerts**, and **privacy-preserving cloud sync**.

> **Disclaimer**: Advisory decision support only; not a laboratory diagnosis. Confirm with an agronomist or extension officer before acting.

---

## Features

- **Offline Leaf Disease Detection**: On-device TensorFlow Lite (`MobileNetV3-Large`) inference with image-quality gating (blur, brightness, resolution, leaf-coverage checks) and confidence-calibrated abstention.
- **Disease Information & Guidance**: Non-chemical, class-specific management steps and per-class probability breakdown.
- **Weather & Early Warning Risk**: Live weather and 7-day forecasts via Open-Meteo, paired with a transparent rule-based disease risk model (`Low` / `Moderate` / `High`) and deduplicated early-warning alerts.
- **Detection History & Offline Sync**: Local SQLite scan storage with privacy-safe JPEG compression (EXIF/GPS stripped) and idempotent background sync to the backend.
- **Security & Privacy**: JWT authentication, PBKDF2-SHA256 password hashing (310k iterations), coarse location rounding (`~11 km`) for weather queries, Fernet encryption for stored farm coordinates, and `FlutterSecureStorage` on Android.

---

## Architecture

```text
┌──────────────────────────┐        HTTPS / REST        ┌──────────────────────────┐
│   Flutter Android App    │ ◄────────────────────────► │     FastAPI Backend      │
│  (mobile/)               │   JWT + Idempotent Sync    │  (backend/)              │
│                          │                            │                          │
│ • TFLite Offline Model   │                            │ • Auth, Profile, Farms   │
│ • Image Quality Gating   │                            │ • Open-Meteo Weather     │
│ • SQLite Local History   │                            │ • Rule-Based Risk Engine │
│ • Decision Table Engine  │                            │ • Alerts & FCM Push      │
└────────────┬─────────────┘                            └────────────┬─────────────┘
             │                                                       │
             └───────────────► shared/*.json ◄───────────────────────┘
                         (Single Source of Truth)
```

---

## Tech Stack

- **Mobile**: Flutter 3.24.5 (Dart 3.5+), Riverpod, GoRouter, `tflite_flutter`, `sqflite`, `dio`, `image_picker`, `flutter_secure_storage`, `connectivity_plus`, `firebase_messaging`
- **Backend**: Python 3.10+, FastAPI, SQLAlchemy 2.0, Alembic, Pydantic v2, PostgreSQL / SQLite, PyJWT, Cryptography (Fernet), HTTPX, Firebase Admin SDK
- **ML Pipeline**: PyTorch, TorchVision (`MobileNetV3-Large`), scikit-learn, ONNX, `onnx2tf`, TensorFlow / `ai-edge-litert`

---

## Project Structure

```text
E:\crop
├── backend/                 # FastAPI API, SQLAlchemy models, Alembic migrations, pytest suite
├── ml/                      # Dataset audit, PyTorch training, calibration, TFLite export & parity
├── mobile/                  # Flutter Android app, screens, TFLite inference, bundled assets
│   └── assets/models/       # Bundled model.tflite, model_meta.json, and parity/ test bundle
├── shared/                  # Single-source-of-truth label maps and decision rules JSON
├── .env.example             # Safe environment variable template
├── .gitignore               # Git ignore rules for Flutter, Python, ML, Android, and secrets
└── docker-compose.yml       # Local PostgreSQL + FastAPI development stack
```

---

## Environment Variable Configuration

Copy `.env.example` to `.env` (never commit `.env`):

```powershell
Copy-Item .env.example .env
```

| Variable | Description | Default / Example |
|---|---|---|
| `CROPCARE_ENV` | `development` \| `test` \| `production` | `development` |
| `CROPCARE_JWT_SIGNING_KEY` | Strong random secret (`>= 32` chars in production) | `change-me` |
| `CROPCARE_COORDS_ENCRYPTION_KEY` | Fernet key for encrypting farm coordinates | *(generated via Fernet)* |
| `CROPCARE_WEATHER_PROVIDER` | `open_meteo` (live, no API key) or `demo` | `open_meteo` |
| `CROPCARE_FCM_CREDENTIALS_FILE` | Path to Firebase service account JSON (optional) | *(empty = disabled)* |
| `CROPCARE_CORS_ORIGINS` | JSON array of allowed origins | `[]` |

---

## Backend Setup

```powershell
cd backend
python -m venv .venv
.\.venv\Scripts\pip.exe install -r requirements-dev.txt
.\.venv\Scripts\pytest.exe -v
.\.venv\Scripts\uvicorn.exe app.main:app --host 0.0.0.0 --port 8000
```

Or using Docker Compose:

```powershell
docker compose up --build
```

---

## Flutter Setup

1. Ensure Flutter (`3.24+`), JDK 21, and Android SDK (Platform 34/35, Build-Tools 34.0.0) are installed.
2. Verify shared assets are in sync:
   ```powershell
   python mobile/tool/sync_shared.py --check
   ```
3. Run analysis, tests, and launch on Android:
   ```powershell
   cd mobile
   flutter pub get
   flutter analyze
   flutter test
   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000
   ```

---

## Android APK Build

```powershell
cd mobile
flutter build apk --release --dart-define=API_BASE_URL=https://your-api-domain.example
```

The release APK is generated at `mobile/build/app/outputs/flutter-apk/app-release.apk`.
*(Configure a release keystore in `mobile/android/app/build.gradle` before Play Store distribution.)*

---

## ML Training & TFLite Export

```powershell
cd ml
python -m venv .venv
.\.venv\Scripts\pip.exe install -e . -r requirements.txt

# 1. Audit dataset & create cluster-level leak-free splits
.\.venv\Scripts\python.exe -m cropcare_ml.audit --label-map ..\shared\label_map_tomato.json --plantvillage <path> --plantdoc <path> --out data\manifests\tomato_manifest.csv

# 2. Train MobileNetV3-Large
.\.venv\Scripts\python.exe -m cropcare_ml.train --config configs\train_tomato.yaml --run-name baseline

# 3. Evaluate, fit temperature scaling & abstention threshold
.\.venv\Scripts\python.exe -m cropcare_ml.evaluate --config configs\train_tomato.yaml --run artifacts\runs\baseline

# 4. Export calibrated TFLite model & verify parity
.\.venv\Scripts\python.exe -m cropcare_ml.export --config configs\train_tomato.yaml --run artifacts\runs\baseline
.\.venv\Scripts\python.exe -m cropcare_ml.parity --export artifacts\export\<version>
```

Copy `model.tflite`, `model_meta.json`, and `parity/` into `mobile/assets/models/`.
