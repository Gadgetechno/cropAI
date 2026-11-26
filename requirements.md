# Requirements Document

## Introduction

CropCare AI is an AI-powered crop disease detection and early warning system designed to help farmers identify crop diseases early through leaf image analysis. This requirements document outlines the scope, features, and functional specifications for a polished demo showcasing the core disease detection workflow integrated with weather-based risk alerts.

**Project Duration**: 3-4 weeks (polished demo)  
**Target Platforms**: Flutter (mobile) + FastAPI (backend) + TensorFlow Lite (ML inference)  
**Primary Users**: Smallholder farmers in rural agricultural areas with limited connectivity  
**Primary Goal**: Demonstrate end-to-end disease detection, diagnosis, recommendations, and weather-based risk alerts

---

## Requirements

# CropCare AI - Polished Demo Requirements

## Overview
Build a working, polished showcase of CropCare AI that demonstrates the core idea: farmers photograph crop leaves, receive AI-powered disease diagnosis with confidence scores, get actionable recommendations, and access weather-based disease risk alerts.

**Timeline**: 3-4 weeks (polished demo scope)  
**Platforms**: Flutter (mobile) + FastAPI (backend) + ML inference

---

## User Stories

### Authentication & Onboarding
- **US-1**: As a farmer, I want to create an account so I can access the app and track disease history.
- **US-2**: As a farmer, I want to log in and log out so I can maintain privacy.
- **US-3**: As a farmer, I want to set up my profile with farm location and crop type.

### Leaf Scanning & Disease Detection
- **US-4**: As a farmer, I want to capture a photo of a leaf using my phone camera.
- **US-5**: As a farmer, I want the app to validate image quality before sending to backend.
- **US-6**: As a farmer, I want to submit my leaf image to get an AI diagnosis.
- **US-7**: As a farmer, I want actionable, non-chemical management steps.

### Dashboard & History
- **US-8**: As a farmer, I want to see a dashboard with weather, disease risk, and recent scans.
- **US-9**: As a farmer, I want to access my scan history to track disease patterns.

### Weather & Disease Risk Alerts
- **US-10**: As a farmer, I want to see a 7-day weather forecast with disease risk alerts.
- **US-11**: As a farmer, I want to understand why the disease risk is high.

### Offline Support & Sync
- **US-12**: As a farmer with inconsistent internet, I want to scan leaves offline and sync when back online.

---

## Functional Requirements

### Backend API Endpoints

#### Authentication
- POST /api/v1/auth/register: Register new user
- POST /api/v1/auth/login: Login user  
- POST /api/v1/auth/refresh: Refresh JWT token

#### User Profile
- GET /api/v1/users/profile: Get user profile
- PUT /api/v1/users/profile: Update profile

#### Disease Diagnosis
- POST /api/v1/diagnose: Submit leaf image, receive diagnosis with confidence and recommendations

#### Recommendations
- GET /api/v1/recommendations/{disease_class}: Get management steps

#### Weather & Risk
- GET /api/v1/weather?lat=X&lon=Y: Get weather + 7-day forecast with disease risk

#### Scans History
- GET /api/v1/scans: Get scan history (paginated)
- POST /api/v1/scans: Save/sync scan to backend (idempotent)

---

## Mobile App Screens

1. **Login Screen**: Email/password input, sign in button
2. **Register Screen**: Email, password, confirm password
3. **Profile Setup Screen**: Farm name, crop type, location, timezone
4. **Dashboard Screen**: Weather, disease risk gauge, recent scans, Scan CTA
5. **Leaf Scanner Screen**: Camera preview, quality feedback, capture/submit
6. **Diagnosis Result Screen**: Disease name, confidence, recommendations
7. **Weather & Alerts Screen**: 7-day forecast with disease risk per day
8. **History Screen**: List of all scans
9. **Profile Screen**: User info, farm info, offline sync status

---

## Non-Functional Requirements

### Performance
- Model inference: < 500ms on mobile
- API response: < 1s (p95)
- UI responsiveness: < 100ms
- App cold start: < 2s

### Offline Support
- Scan capture works offline
- Quality checks work offline
- Diagnosis requests queued if offline, sent when online
- Weather shows cached data (5-min TTL)
- Automatic sync on reconnect

### Security
- JWT auth with 24-hour expiry
- PBKDF2-SHA256 password hashing (310k iterations)
- FlutterSecureStorage for tokens
- EXIF/GPS stripped from images
- Location coarse-rounded (~11 km)
- HTTPS only

### Database
- Mobile: SQLite
- Backend: PostgreSQL

### Model & Inference
- Pre-trained MobileNetV3-Large via TFLite
- Input: 256x256 or 224x224 RGB
- Temperature calibration on backend
- Model size < 50MB

---

## Success Criteria

- ✅ User can register, log in, set up profile
- ✅ User can capture leaf image with real-time quality feedback
- ✅ App sends image to backend and receives diagnosis with confidence
- ✅ Diagnosis result screen displays disease, confidence, recommendations
- ✅ Weather & Alerts screen shows 7-day forecast with disease risk
- ✅ Dashboard shows weather, disease risk, recent scans
- ✅ Scan history persists locally and syncs to backend (idempotent)
- ✅ App works offline
- ✅ All screens match showcase design
- ✅ < 2s end-to-end diagnosis time
- ✅ No crashes in happy path

---

## Assumptions

1. Pre-trained MobileNetV3-Large model available as TFLite
2. 10-20 common crop disease classes
3. Open-Meteo API for free weather access
4. Android API 26+, mid-range processor
5. Local development with Docker
6. Using off-the-shelf pre-trained model
7. Firebase infrastructure in place

---

## Out of Scope

- Push notifications (future)
- Real-time collaborative features
- Advanced analytics dashboard
- Multi-language support
- In-app purchases
- Custom model training
- Bluetooth integration

