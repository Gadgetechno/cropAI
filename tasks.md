# Implementation Tasks

## Overview

This document breaks down the design into actionable implementation tasks organized by component and feature area. Each task includes:
- **Objective**: What needs to be delivered
- **Acceptance Criteria**: How to verify completion
- **Estimated Effort**: Story points (1-13 scale)
- **Dependencies**: Blocking tasks
- **Notes**: Implementation hints

**Timeline**: 3-4 weeks (20-22 working days)  
**Team Capacity**: 1 developer  
**Recommended Pace**: 10-15 points/week

---

## Phase 1: Backend Foundation (Days 1-3)

### Task B1: Database Schema & Migrations
**Objective**: Set up PostgreSQL schema with Alembic migrations for users, scans, disease_classes, recommendations, auth_tokens tables.

**Acceptance Criteria**:
- ✅ Alembic migration created (`0001_initial.py`)
- ✅ All 5 tables created with correct columns, constraints, indexes
- ✅ Foreign key relationships established
- ✅ Unique constraint on `scans.scan_uuid` for idempotence
- ✅ Migration runs without errors: `alembic upgrade head`

**Effort**: 3 points  
**Dependencies**: None  
**Notes**: 
- Use SQLAlchemy ORM models in `app/db/models.py` to define schema
- Create indexes on `users.email`, `scans.user_id`, `scans.scan_uuid`, `scans.created_at`
- Seed disease_classes and recommendations into database (fixture data)

---

### Task B2: Authentication Service & Endpoints
**Objective**: Implement auth service with password hashing, JWT generation, and endpoints for register/login/refresh.

**Acceptance Criteria**:
- ✅ `AuthService` class with `register()`, `login()`, `verify_token()`, `refresh_token()` methods
- ✅ PBKDF2-SHA256 password hashing with 310k iterations
- ✅ JWT token generation (24-hour expiry) and refresh token support
- ✅ POST /api/v1/auth/register endpoint (201 Created or 409 Conflict)
- ✅ POST /api/v1/auth/login endpoint (200 OK or 401 Unauthorized)
- ✅ POST /api/v1/auth/refresh endpoint
- ✅ Unit tests for password validation and JWT generation
- ✅ Integration test for full auth flow (register → login → refresh)

**Effort**: 5 points  
**Dependencies**: Task B1  
**Notes**:
- Use `passlib` for PBKDF2 hashing, `python-jose` for JWT
- Store password hash in `users.password_hash`
- JWT payload: `{user_id, email, exp}`
- Refresh token stored in `auth_tokens` table

---

### Task B3: User Profile Service & Endpoints
**Objective**: Implement user profile endpoints to get and update profile (farm name, crop type, location, timezone).

**Acceptance Criteria**:
- ✅ GET /api/v1/users/profile endpoint (returns user profile)
- ✅ PUT /api/v1/users/profile endpoint (updates profile)
- ✅ Location coarse-rounding logic (0.1 degree ~11 km)
- ✅ Exact location encryption with Fernet (private key in .env)
- ✅ JWT authentication required on both endpoints
- ✅ 400/422 errors for invalid input
- ✅ Integration test for profile CRUD

**Effort**: 3 points  
**Dependencies**: Task B2  
**Notes**:
- Coarse-round using `round(lat, 1)` / `round(lon, 1)`
- Store exact coordinates encrypted in `location_lat_encrypted`, decrypt on retrieval
- Pydantic schema validation for email format, timezone valid choice

---

## Phase 2: ML & Diagnosis (Days 4-6)

### Task B4: TFLite Model Setup & Calibration
**Objective**: Download/prepare pre-trained MobileNetV3-Large model, load in backend, implement temperature calibration.

**Acceptance Criteria**:
- ✅ Pre-trained MobileNetV3-Large model (TFLite format) downloaded and saved
- ✅ Model metadata with class labels and calibration parameters (alpha per class)
- ✅ Model loads on backend startup without errors
- ✅ `DiagnosisService` class with `_load_tflite_model()` and `_load_calibration()` methods
- ✅ Temperature calibration applied correctly: `calibrated_logits = logits / alpha`
- ✅ Softmax probabilities computed and scaled to 0-100%
- ✅ Unit test verifies calibration improves confidence alignment

**Effort**: 3 points  
**Dependencies**: None  
**Notes**:
- Use `tensorflow-lite` Python package or `onnx2tf` for model loading
- Model input: 224x224 RGB, normalized ImageNet mean/std
- Store alpha per disease class in JSON metadata file
- Download model from: PlantVillage dataset, TensorFlow Hub, or Hugging Face

---

### Task B5: Image Processing & Validation (Backend)
**Objective**: Implement backend image validation and preprocessing before inference.

**Acceptance Criteria**:
- ✅ Image format validation (JPEG, PNG)
- ✅ Image size validation (minimum 400x400px)
- ✅ EXIF data stripped before processing
- ✅ Image resized to model input size (224x224)
- ✅ Image normalized with ImageNet mean/std
- ✅ Error handling: Return 400 for invalid format, 422 for size/format issues
- ✅ Unit tests for validation and preprocessing

**Effort**: 2 points  
**Dependencies**: Task B4  
**Notes**:
- Use Pillow for image operations
- Use `piexif` or `PIL.Image.getexif()` to strip EXIF
- Handle edge cases: animated GIFs, corrupted files

---

### Task B6: Inference & Diagnosis Endpoint
**Objective**: Implement POST /api/v1/diagnose endpoint that runs TFLite inference and returns diagnosis.

**Acceptance Criteria**:
- ✅ POST /api/v1/diagnose accepts multipart/form-data with image file
- ✅ Image preprocessed and validated
- ✅ TFLite model infers disease class and confidence
- ✅ Temperature calibration applied
- ✅ Response includes: scan_id (UUID), disease_class, confidence, calibrated_confidence, severity, recommendations, model_version, inference_time_ms
- ✅ Errors: 400 (invalid image), 422 (format/size issues), 503 (model error)
- ✅ Diagnosis result saved to `scans` table with pending sync flag
- ✅ Integration test with sample leaf image

**Effort**: 5 points  
**Dependencies**: Task B4, Task B5, Task B3  
**Notes**:
- Generate `scan_id` as UUID v4
- Save scan to database immediately (before returning to mobile)
- Inference time measured with `time.time()` or `timeit`
- Recommendations fetched from `recommendations` table based on disease_class

---

### Task B7: Recommendations Service & Endpoint
**Objective**: Implement GET /api/v1/recommendations/{disease_class} endpoint.

**Acceptance Criteria**:
- ✅ GET /api/v1/recommendations/{disease_class} returns disease info + severity-based recommendations
- ✅ Recommendations grouped by severity: low, moderate, high
- ✅ Disease description, symptoms, prevention tips included
- ✅ 404 if disease_class not found
- ✅ Database seed: All disease classes and recommendations populated
- ✅ Response schema matches design spec

**Effort**: 2 points  
**Dependencies**: Task B1  
**Notes**:
- Load recommendations from `disease_classes` and `recommendations` tables
- Seed data from JSON file or Django fixture
- Include 3-5 recommendations per severity level

---

## Phase 3: Weather & Risk (Days 7-8)

### Task B8: Weather Service & Open-Meteo Integration
**Objective**: Implement weather API integration with Open-Meteo and disease risk calculation.

**Acceptance Criteria**:
- ✅ `WeatherService` async method `get_weather_forecast(lat, lon)` fetches from Open-Meteo
- ✅ Returns current weather + 7-day forecast
- ✅ Caching implemented: 5-minute TTL (use Redis or simple in-memory cache)
- ✅ Disease risk calculated per day (Low/Moderate/High)
- ✅ Risk reason explained (e.g., "High humidity + warm temp = ideal for Early Blight")
- ✅ Integration test with real API call (mocked in CI/CD)

**Effort**: 4 points  
**Dependencies**: None  
**Notes**:
- Open-Meteo free API: `https://api.open-meteo.com/v1/forecast`
- Query params: `latitude`, `longitude`, `current`, `hourly` (optional), `daily`, `forecast_days=7`
- For MVP: Use in-memory cache (dict with timestamp), upgrade to Redis later

---

### Task B9: Disease Risk Model (Rule-Based)
**Objective**: Implement rule-based disease risk calculation based on weather conditions.

**Acceptance Criteria**:
- ✅ `RiskModel` class with `calculate_risk(day_forecast, crop_type)` method
- ✅ Rules defined per disease class: temperature, humidity, rainfall, days since rain
- ✅ Returns: risk_level (Low/Moderate/High), affected_diseases, risk_reason
- ✅ Rules stored in JSON config file (`disease_risk_rules.json`)
- ✅ Unit tests verify risk calculation matches expected thresholds
- ✅ Example rule for tomato Early Blight: High if temp > 15°C AND humidity > 80% AND rainfall > 2mm

**Effort**: 3 points  
**Dependencies**: Task B8  
**Notes**:
- Rules can be simple thresholds or complex formulas (e.g., weighted score)
- Store rules in `/shared/disease_risk_rules.json` (single source of truth)
- Example rule format:
  ```json
  {
    "crop": "tomato",
    "disease": "Early_Blight",
    "risk_low": {"temp_max": 15, "humidity_max": 60},
    "risk_high": {"temp_min": 15, "humidity_min": 80, "rainfall_min": 2}
  }
  ```

---

### Task B10: Weather Endpoint
**Objective**: Implement GET /api/v1/weather?lat=X&lon=Y endpoint.

**Acceptance Criteria**:
- ✅ GET /api/v1/weather endpoint with lat/lon parameters
- ✅ Returns current weather + 7-day forecast with disease risk per day
- ✅ Caching: 5-minute TTL, return cached if available
- ✅ Response schema matches design spec
- ✅ Error handling: Invalid coordinates, API timeout
- ✅ Integration test

**Effort**: 2 points  
**Dependencies**: Task B8, Task B9  
**Notes**:
- Use `cache_control` header or custom cache management
- Coarse-rounding already applied by mobile, but validate on backend

---

## Phase 4: Backend Sync & API Polish (Days 9-10)

### Task B11: Idempotent Scan Sync Endpoint
**Objective**: Implement POST /api/v1/scans endpoint for idempotent scan sync.

**Acceptance Criteria**:
- ✅ POST /api/v1/scans accepts scan_uuid, diagnosis_result, timestamp
- ✅ Checks if scan_uuid already exists in database
- ✅ If exists: Returns 200 OK with existing server_scan_id (idempotence)
- ✅ If new: Creates scan record, returns 201 Created with new server_scan_id
- ✅ Unique constraint on scan_uuid prevents duplicates at DB level
- ✅ Integration test verifies idempotence (submit same scan twice)

**Effort**: 2 points  
**Dependencies**: Task B1, Task B6  
**Notes**:
- Query: `SELECT id FROM scans WHERE scan_uuid = ?`
- If found: Return existing, else INSERT new
- Use database transaction for atomicity

---

### Task B12: Scan History Endpoint
**Objective**: Implement GET /api/v1/scans paginated endpoint.

**Acceptance Criteria**:
- ✅ GET /api/v1/scans?limit=20&offset=0 returns paginated scans
- ✅ Limits: max 100 items per page, default 20
- ✅ Returns: scans list, total count, limit, offset
- ✅ Sorted by created_at (newest first)
- ✅ Includes: scan_id, disease_class, disease_name, confidence, timestamp, image_url
- ✅ Integration test for pagination

**Effort**: 2 points  
**Dependencies**: Task B1, Task B6  
**Notes**:
- Use SQLAlchemy `.limit()` and `.offset()`
- ORDER BY created_at DESC

---

### Task B13: Global Exception Handling & Logging
**Objective**: Implement consistent error handling and logging across all endpoints.

**Acceptance Criteria**:
- ✅ All endpoints return consistent error format: `{detail, status_code, error_code}`
- ✅ 400, 401, 403, 404, 422, 500, 503 error handlers defined
- ✅ No PII in logs (email, passwords, full image data)
- ✅ Structured logging: timestamp, level, endpoint, user_id, error message
- ✅ Request/response logging (debug level)
- ✅ Exception tracking setup (Sentry or similar, optional)

**Effort**: 2 points  
**Dependencies**: None  
**Notes**:
- Use FastAPI exception handlers
- Configure logging with `logging` module or `loguru`

---

## Phase 5: Mobile Frontend - Core Features (Days 11-15)

### Task M1: Project Setup & Dependencies
**Objective**: Set up Flutter project with Riverpod, GoRouter, Dio, TFLite Flutter, SQLite, and other dependencies.

**Acceptance Criteria**:
- ✅ pubspec.yaml configured with all dependencies
- ✅ `flutter pub get` succeeds without errors
- ✅ `flutter analyze` passes (no analysis issues)
- ✅ Project structure created as per design
- ✅ Main app widget (`app/app.dart`) initializes Riverpod and GoRouter
- ✅ Build configuration for local development (API_BASE_URL dart-define)

**Effort**: 2 points  
**Dependencies**: None  
**Notes**:
- Use `--dart-define=API_BASE_URL=http://10.0.2.2:8000` for Android emulator
- Ensure Flutter 3.24.5+, Dart 3.5+

---

### Task M2: SQLite Local Persistence
**Objective**: Set up SQLite database with tables for scans, tokens, prefs, cached_weather.

**Acceptance Criteria**:
- ✅ SQLite database initialized on app startup
- ✅ All 4 tables created (scans, auth_tokens, user_prefs, cached_weather)
- ✅ `SqfliteService` or `ScanLocalDatasource` classes for CRUD operations
- ✅ Methods: saveScan, getScan, getAllScans, updateScan, getSync PendingScans, markSynced
- ✅ Database migrations if schema changes (SQLite versioning)
- ✅ Unit tests for local operations

**Effort**: 3 points  
**Dependencies**: Task M1  
**Notes**:
- Use `sqflite` package
- Database file: `/data/data/com.example.cropcare/app_flutter/cropcare.db`
- Schema versioning: Use `onCreate`, `onUpgrade` callbacks

---

### Task M3: HTTP Client & Network Layer
**Objective**: Implement Dio HTTP client with JWT auth interceptor and error handling.

**Acceptance Criteria**:
- ✅ `DioHttpClient` class wrapping Dio
- ✅ JWT auth interceptor: Adds `Authorization: Bearer <token>` to all requests
- ✅ Error interceptor: Handles 401 (unauthorized) and other errors
- ✅ Request/response logging (debug level)
- ✅ Retry logic: Exponential backoff for network errors (1s, 2s, 4s, 8s max)
- ✅ Timeout: 10s connect, 10s receive
- ✅ Unit tests for interceptors

**Effort**: 3 points  
**Dependencies**: Task M1, Task M2  
**Notes**:
- Use Dio interceptors for auth and error handling
- Token retrieved from FlutterSecureStorage or SharedPreferences

---

### Task M4: Authentication Screens (Login & Register)
**Objective**: Implement login and register screens with form validation and error handling.

**Acceptance Criteria**:
- ✅ LoginScreen: Email input, password input, sign in button, link to register
- ✅ RegisterScreen: Email, password, confirm password, terms checkbox, create account button
- ✅ Form validation: Email format, password strength
- ✅ Loading indicator during API call
- ✅ Error display: Toast or snackbar with error message
- ✅ Success: Navigate to profile setup (register) or dashboard (login)
- ✅ UI matches showcase design (colors, spacing, typography)
- ✅ Integration test with mock API

**Effort**: 4 points  
**Dependencies**: Task M3, Task B2  
**Notes**:
- Use Riverpod `StateNotifierProvider` for auth state
- Form validation: Email regex, password >= 8 chars with special char
- Error handling: Display API error message or generic "Failed to register"

---

### Task M5: Profile Setup Screen
**Objective**: Implement post-registration profile setup screen.

**Acceptance Criteria**:
- ✅ ProfileSetupScreen: Farm name input, crop type dropdown, location picker (GPS or manual), timezone
- ✅ GPS location retrieval with permission handling
- ✅ Manual location entry (lat/lon text fields)
- ✅ Timezone auto-detection or dropdown selection
- ✅ Save button: POST to /api/v1/users/profile
- ✅ Success: Navigate to dashboard
- ✅ Error handling and loading state
- ✅ UI matches showcase design

**Effort**: 3 points  
**Dependencies**: Task M4, Task B3  
**Notes**:
- Use `geolocator` or `location` package for GPS
- Crop types: tomato, potato, wheat, rice, cotton (hardcoded list)
- Timezone: `flutter_timezone` package

---

### Task M6: Dashboard Screen
**Objective**: Implement home/dashboard screen showing weather, disease risk, recent scans.

**Acceptance Criteria**:
- ✅ DashboardScreen layout: Greeting + location, weather widget, disease risk gauge, recent scans list, "Scan a Leaf" CTA
- ✅ Fetch user profile, weather, recent scans on load
- ✅ Pull-to-refresh: Reload weather, sync pending scans
- ✅ Tap weather → WeatherScreen
- ✅ Tap "Scan a Leaf" → LeafScannerScreen
- ✅ Tap scan in history → DiagnosisResultScreen
- ✅ Offline: Show cached data with "offline" indicator
- ✅ Sync status indicator (pending scans count)
- ✅ UI matches showcase design (cards, colors, icons)

**Effort**: 5 points  
**Dependencies**: Task M2, Task M3, Task M5  
**Notes**:
- Use Riverpod providers: `userProfileProvider`, `weatherProvider`, `scansProvider`
- Weather refresh: Call weather API with user's location (coarse-rounded on client)
- Sync service: Check for pending scans and attempt sync if online

---

### Task M7: Leaf Scanner Screen
**Objective**: Implement camera interface for leaf image capture with real-time quality feedback.

**Acceptance Criteria**:
- ✅ LeafScannerScreen: Full-screen camera preview with guidance overlay
- ✅ Guidance text: "Frame entire leaf in center"
- ✅ Buttons: Capture, Retake, Gallery (for testing)
- ✅ Camera permission handling: Request and show UI if denied
- ✅ Image preview after capture with Retake/Submit buttons
- ✅ Real-time quality feedback overlay (while framing or after capture)
- ✅ Quality checks: Blur, brightness, resolution, leaf coverage
- ✅ Visual feedback: Green checkmark (good), yellow/red warning (poor)
- ✅ User can override and submit despite warnings
- ✅ UI matches showcase design

**Effort**: 5 points  
**Dependencies**: Task M1  
**Notes**:
- Use `image_picker` for camera/gallery access
- Use `camera` package for live preview (or `image_picker` with camera intent)
- Quality validation: Implement locally (Laplacian variance, brightness, resolution, edge detection for leaf coverage)
- Store captured image to temp file for preview

---

### Task M8: Image Quality Validator (Mobile)
**Objective**: Implement local image quality validation logic.

**Acceptance Criteria**:
- ✅ `ImageQualityValidator` class with static `validate(File)` method
- ✅ Checks: Blur (Laplacian variance > 100), brightness (50-200), resolution (>400x400), leaf coverage (20-80%)
- ✅ Returns: `ValidationResult` with status and message
- ✅ Real-time feedback in UI while framing (optional: use OpenCV or simple heuristics)
- ✅ Post-capture validation before submit
- ✅ Unit tests with sample images

**Effort**: 3 points  
**Dependencies**: Task M7  
**Notes**:
- Laplacian variance: Use `cv2.Laplacian()` via `opencv_flutter` or implement simplified version
- Brightness: Average pixel intensity across image
- Leaf coverage: Edge detection + contour detection or ML-based (optional)
- For MVP: Use simple heuristics, can upgrade to ML later

---

### Task M9: Diagnosis Submission & Result Screen
**Objective**: Send leaf image to backend, display diagnosis results with recommendations.

**Acceptance Criteria**:
- ✅ Image submitted to POST /api/v1/diagnose endpoint
- ✅ Loading indicator during upload and inference
- ✅ Diagnosis result displayed: Disease name, confidence gauge, calibrated confidence
- ✅ Recommendations shown as numbered list with icons
- ✅ Severity indicator (Low/Moderate/High color-coded)
- ✅ "Confirm with Expert" prompt if confidence < 70%
- ✅ Share button: Export diagnosis as PDF or image
- ✅ Save button: Persist to history
- ✅ Back button: Return to scan list
- ✅ Error handling: Network timeout, model error, invalid image
- ✅ Offline: Save locally with pending_sync flag
- ✅ UI matches showcase design

**Effort**: 5 points  
**Dependencies**: Task M7, Task M3, Task B6  
**Notes**:
- Save result to SQLite with synced=false if offline
- Use UUID for scan_id (generate on mobile)
- Share: Use `share_plus` package or export as PDF with `pdf` package (optional)
- Confidence gauge: `SfCircularGauge` or custom widget

---

### Task M10: Weather & Alerts Screen
**Objective**: Implement weather forecast screen with 7-day forecast and disease risk.

**Acceptance Criteria**:
- ✅ WeatherScreen layout: Current weather card, 7-day forecast cards, alerts banner
- ✅ Each day: High/low temp, humidity, rainfall, risk level (color-coded), disease names
- ✅ Tap day: Show risk reason in detail (or inline expansion)
- ✅ Alerts: Banner for high-risk days with actionable text
- ✅ Refresh button + last updated timestamp
- ✅ Offline: Show cached weather with "offline" label
- ✅ Manual location edit (optional): Tap to change location
- ✅ UI matches showcase design (cards, icons, colors)

**Effort**: 4 points  
**Dependencies**: Task M2, Task M3, Task B10  
**Notes**:
- Fetch weather on screen load, cache locally
- Color coding: Green (Low risk), Yellow (Moderate), Red (High risk)
- Last updated: Store timestamp locally, display relative time (e.g., "5 min ago")

---

### Task M11: History Screen
**Objective**: Implement paginated scan history screen.

**Acceptance Criteria**:
- ✅ HistoryScreen: List of all scans (paginated, 20 per page)
- ✅ Each item: Thumbnail, disease name, confidence %, timestamp, sync status icon
- ✅ Infinite scroll or pagination buttons
- ✅ Tap scan: Navigate to DiagnosisResultScreen (read-only)
- ✅ Pull-to-refresh: Load latest scans
- ✅ Sync status: Checkmark (synced) or spinner (pending)
- ✅ Swipe-to-delete option (optional)
- ✅ Offline: Show local scans only
- ✅ UI matches showcase design

**Effort**: 3 points  
**Dependencies**: Task M2, Task M3  
**Notes**:
- Pagination: Offset-based (0, 20, 40, ...)
- Load from SQLite (offline) or API (online)
- Sync indicator: Show based on `synced` flag in local DB

---

### Task M12: Profile Screen
**Objective**: Implement user profile and settings screen.

**Acceptance Criteria**:
- ✅ ProfileScreen: Display user info, farm info, timezone, offline sync status
- ✅ Show: User email, farm name, crop type, location (coarse), last sync time
- ✅ "Edit Profile" button: Navigate to ProfileSetupScreen (editable mode)
- ✅ Offline sync status: X pending scans, last sync timestamp
- ✅ Manual sync button (refresh)
- ✅ Logout button with confirmation dialog
- ✅ UI matches showcase design

**Effort**: 2 points  
**Dependencies**: Task M2, Task M5  
**Notes**:
- Load user profile from local SharedPreferences or API
- Show sync status from local database (pending scans count)

---

## Phase 6: Mobile State Management & Navigation (Days 16-17)

### Task M13: Riverpod Providers Setup
**Objective**: Implement all Riverpod providers for state management.

**Acceptance Criteria**:
- ✅ `authNotifierProvider`: StateNotifierProvider for auth state (login, register, logout)
- ✅ `userProfileProvider`: FutureProvider for user profile data
- ✅ `weatherProvider`: FutureProvider.family for location-based weather
- ✅ `scansProvider`: FutureProvider.family for paginated scans
- ✅ `connectivityProvider`: StreamProvider for network connectivity
- ✅ `syncServiceProvider`: Provider for sync service
- ✅ `tokenStorageProvider`: Provider for secure token storage
- ✅ Proper invalidation and refresh logic
- ✅ Unit tests for providers

**Effort**: 4 points  
**Dependencies**: Task M2, Task M3  
**Notes**:
- Use `StateNotifier` for mutable state (auth)
- Use `FutureProvider` for async operations
- Use `.family` modifier for parameterized providers
- Implement `.watch()` and `.invalidate()` correctly

---

### Task M14: GoRouter Navigation Setup
**Objective**: Implement declarative routing with GoRouter.

**Acceptance Criteria**:
- ✅ GoRouter configured with all 9 screens
- ✅ Route paths: /login, /register, /profile-setup, /home, /scanner, /diagnosis/:scanId, /weather, /history, /profile
- ✅ ShellRoute for bottom navigation (home section with sub-routes)
- ✅ Redirect logic: Unauthenticated users → /login
- ✅ Deep linking support (future-ready)
- ✅ Smooth transitions between screens
- ✅ Unit tests for routing logic

**Effort**: 2 points  
**Dependencies**: Task M1, Task M4  
**Notes**:
- Use GoRouter.go() and GoRouter.push() for navigation
- Implement custom redirect logic for auth check
- Animation: Use CupertinoPageRoute or Material3Transition

---

### Task M15: Offline Sync Service
**Objective**: Implement background sync service for pending scans.

**Acceptance Criteria**:
- ✅ `SyncService` class with `syncPendingScans()` method
- ✅ Idempotent sync: Use scan_uuid for deduplication
- ✅ Automatic sync on app resume/foreground (connectivity change)
- ✅ Manual sync via refresh button
- ✅ Retry logic: Exponential backoff (1s, 2s, 4s, 8s)
- ✅ Update SQLite after successful sync: Mark synced=true, store server_scan_id
- ✅ Error handling: Partial sync (some succeed, some fail), retry later
- ✅ Sync indicator on UI
- ✅ Integration test with mock API

**Effort**: 4 points  
**Dependencies**: Task M2, Task M3, Task B11  
**Notes**:
- Use `connectivity_plus` to detect online/offline transitions
- Trigger sync automatically on app resume or connectivity change
- Show sync progress (X of Y scans synced)

---

## Phase 7: Integration & Polish (Days 18-20)

### Task I1: End-to-End Integration Test
**Objective**: Test complete user journey: register → scan → diagnosis → sync → weather.

**Acceptance Criteria**:
- ✅ User registers and logs in successfully
- ✅ User sets up profile with location and crop type
- ✅ User captures leaf image with quality feedback
- ✅ App submits image to backend and receives diagnosis
- ✅ Diagnosis result displayed with recommendations
- ✅ User views weather forecast with disease risk
- ✅ App syncs scan to backend (idempotent)
- ✅ Scan appears in history with sync status
- ✅ No crashes or unhandled exceptions
- ✅ Performance: < 2s end-to-end diagnosis time
- ✅ Recorded as demo video or test script

**Effort**: 3 points  
**Dependencies**: All tasks B1-B13, M1-M15  
**Notes**:
- Test on physical Android device (or emulator)
- Use test user account
- Measure timings: image capture, upload, inference, response
- Record any issues for fixing

---

### Task I2: Error Handling & Edge Cases
**Objective**: Test and fix error scenarios across app and backend.

**Acceptance Criteria**:
- ✅ Network timeout: App retries with exponential backoff, shows error after max retries
- ✅ Model failure: Backend returns 503, app shows "Service temporarily unavailable"
- ✅ Invalid image: Backend returns 400, app shows "Invalid image format"
- ✅ Blurry image: App warns user, allows override
- ✅ Offline scan: App saves locally, syncs when online
- ✅ Duplicate scan submit: Idempotent, no duplicate on backend
- ✅ Unauthorized (401): App clears token, redirects to login
- ✅ SQLite corruption: App resets cache, re-downloads
- ✅ No PII in error messages (logs, UI)
- ✅ All errors tested and documented

**Effort**: 3 points  
**Dependencies**: All tasks  
**Notes**:
- Test scenarios: WiFi off, slow network, server down, invalid image, corrupt database
- Use mock API (MockHttpClient) for deterministic error testing

---

### Task I3: Performance Optimization
**Objective**: Profile and optimize app and backend for target performance metrics.

**Acceptance Criteria**:
- ✅ Model inference: < 500ms (p95: 300ms, p99: 500ms)
- ✅ API response: < 1s (p95), < 2s (p99)
- ✅ UI transitions: < 100ms (perceived instant)
- ✅ App cold start: < 2s
- ✅ Memory usage: < 150MB on start, < 250MB peak
- ✅ No jank (dropped frames) in scrolling or animations
- ✅ Image compression: 500KB average upload size
- ✅ Profiling report: Flamegraph or similar showing bottlenecks
- ✅ Optimization done: Code review and documentation

**Effort**: 3 points  
**Dependencies**: All tasks  
**Notes**:
- Use Flutter DevTools for profiling
- Use `time` module on backend for inference timing
- Optimize: Image compression, lazy loading, caching, database indexing

---

### Task I4: UI/UX Polish & Design Alignment
**Objective**: Polish UI to match showcase design exactly.

**Acceptance Criteria**:
- ✅ Colors: Green (#2D7A3F primary), Orange (#F39C12 warning), Red (#E74C3C alert), Gray secondary
- ✅ Typography: Roboto sans-serif, correct font sizes and weights
- ✅ Spacing: 8dp/16dp/24dp base units applied throughout
- ✅ Icons: Material Design icons for all actions, custom disease/weather icons
- ✅ Border radius: 8dp for cards, 4dp for buttons
- ✅ Touch targets: 48dp minimum for all buttons
- ✅ Responsive: Layouts adapt to 4.5" - 6.5" screens
- ✅ Accessibility: Text contrast WCAG AA, alt text for icons
- ✅ Animations: Smooth transitions (100-300ms)
- ✅ No hardcoded colors/spacing: Use theme/constants
- ✅ Screenshots match showcase on multiple device sizes

**Effort**: 3 points  
**Dependencies**: All mobile screens (M4-M12)  
**Notes**:
- Create theme.dart with all colors, typography, spacing
- Use ThemeData for Material design consistency
- Test on multiple screen sizes (4.5", 5", 5.5", 6", 6.5")

---

### Task I5: Documentation & README
**Objective**: Document setup instructions, API reference, and architecture.

**Acceptance Criteria**:
- ✅ README.md with project overview, features, tech stack
- ✅ Setup instructions: Backend (Docker), mobile (Flutter), ML model setup
- ✅ API documentation: OpenAPI schema (Swagger) or manual docs
- ✅ Architecture diagram and component descriptions
- ✅ Database schema documentation
- ✅ Troubleshooting guide (common issues)
- ✅ Contributing guidelines (code style, commit messages)
- ✅ Demo instructions: How to run end-to-end flow
- ✅ Performance metrics documented
- ✅ Known limitations and future work

**Effort**: 2 points  
**Dependencies**: All tasks  
**Notes**:
- Use Markdown format
- Include screenshots/diagrams where helpful
- Keep README concise, link to detailed docs

---

### Task I6: Demo Preparation
**Objective**: Prepare polished demo with sample data and demo script.

**Acceptance Criteria**:
- ✅ Demo user account created with preset profile
- ✅ Sample leaf images (healthy + diseased) included in test data
- ✅ Demo script: Step-by-step walkthrough of features
- ✅ Backend pre-populated with 10 disease classes and recommendations
- ✅ Weather API responses mocked for consistency (offline demo mode optional)
- ✅ All screens styled and polished (no debug logs, errors, or placeholder text)
- ✅ Demo video recorded (optional): 2-3 minute walkthrough
- ✅ Presentation deck (optional): Slides explaining app and features
- ✅ Ready for stakeholder review

**Effort**: 2 points  
**Dependencies**: All tasks  
**Notes**:
- Create demo.sh or similar script to reset app state
- Pre-populate database with known good data
- Document demo flow: "Register → Scan → View Results → Check Weather → Sync"

---

## Task Dependencies Map

```
B1 (Schema)
  ├─→ B2 (Auth)
  ├─→ B3 (Profile)
  ├─→ B7 (Recommendations)
  └─→ B9 (Risk Model)
        ├─→ B8 (Weather)
        └─→ B10 (Weather Endpoint)

B4 (TFLite Model)
  ├─→ B5 (Image Validation)
  └─→ B6 (Diagnosis Endpoint)
        └─→ B11 (Sync Endpoint)
        └─→ B12 (History Endpoint)

B2, B3 (Backend Auth/Profile)
  └─→ M4, M5 (Mobile Auth Screens)
        └─→ M6 (Dashboard)
        ├─→ M7 (Leaf Scanner)
        ├─→ M10 (Weather)
        ├─→ M11 (History)
        └─→ M12 (Profile)

M1 (Setup)
  ├─→ M2 (SQLite)
  ├─→ M3 (HTTP Client)
  ├─→ M13 (Providers)
  └─→ M14 (Router)
        ├─→ M4-M12 (All Screens)
        └─→ M15 (Sync Service)

All Tasks
  └─→ I1-I6 (Integration & Polish)
```

---

## Effort Summary

| Phase | Tasks | Total Points | Estimated Days | Cumulative |
|-------|-------|--------------|-----------------|-----------|
| 1: Backend Foundation | B1-B3 | 11 | 2-3 | 2-3 |
| 2: ML & Diagnosis | B4-B7 | 12 | 2-3 | 4-6 |
| 3: Weather & Risk | B8-B10 | 9 | 1-2 | 5-8 |
| 4: Sync & Polish | B11-B13 | 6 | 1 | 6-9 |
| 5: Mobile Core | M1-M12 | 42 | 5-6 | 11-15 |
| 6: State Mgmt & Nav | M13-M15 | 10 | 2 | 13-17 |
| 7: Integration & Polish | I1-I6 | 16 | 2-3 | 15-20 |
| **TOTAL** | **40 tasks** | **106 points** | **15-20 days** | **15-20 days** |

**Recommended Pace**: 10-15 points/week = 7-10 weeks (but phased for 20-day sprint with 1 developer)

---

## Priority & Phasing

**Critical Path** (Must complete before demo):
1. Backend auth, diagnosis, weather (B1-B10)
2. Mobile screens, scanner, results (M1-M12)
3. Sync, error handling (B11-B12, M15)
4. Integration test (I1)

**Nice-to-Have** (If time):
- Performance optimization (I3)
- UI polish (I4)
- Advanced documentation (I5)
- Demo video (I6)

---

## Notes for Implementation

- **Daily Standup**: Track progress against tasks, flag blockers early
- **Testing**: Write unit tests as you go, not after
- **Code Review**: Review before merging to main
- **Commits**: One commit per task (or logical group)
- **Versioning**: Tag releases at phase boundaries (v0.1.0, v0.2.0, etc.)
- **Feedback Loop**: Demo to stakeholders at key milestones (phase 4, 6, 7)

