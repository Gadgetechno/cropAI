# Design Document

## Introduction

This design document translates the CropCare AI requirements into a detailed technical architecture. It specifies system components, data flows, API contracts, database schemas, mobile UI architecture, and implementation patterns that guide development of the polished demo.

**Scope**: Covers backend (FastAPI), mobile (Flutter), ML inference (TFLite), and local persistence (SQLite)  
**Target**: 3-4 week implementation with polished UX/performance  
**Reference**: [requirements.md](./requirements.md)

---

## System Architecture

### High-Level Architecture Diagram

```
┌─────────────────────────────────────────────────────────────────┐
│                      Flutter Mobile App                         │
│  ┌──────────┐  ┌──────────────┐  ┌────────────────────────┐    │
│  │ UI Layer │  │ State Mgmt   │  │ Local Persistence      │    │
│  │ (Screens)│─→│ (Riverpod)   │  │ (SQLite + SharedPrefs) │    │
│  └──────────┘  └──────────────┘  └────────────────────────┘    │
│        ↓               ↓                      ↓                  │
│  ┌────────────────────────────────────────────────────────┐     │
│  │ Data Layer (Repositories)                              │     │
│  │  - AuthRepository  - ScanRepository  - WeatherRepo     │     │
│  └────────────────────────────────────────────────────────┘     │
│        ↓                                                         │
│  ┌────────────────────────────────────────────────────────┐     │
│  │ Network Layer (Dio + HttpClient)                       │     │
│  │  - JWT Auth  - SSL/TLS  - Retry Logic                  │     │
│  └────────────────────────────────────────────────────────┘     │
└──────────────────┬───────────────────────────────────────────────┘
                   │ HTTPS
         ┌─────────▼──────────┐
         │  FastAPI Backend   │
         │  ┌─────────────────┤
         │  │ /api/v1/auth    │
         │  │ /api/v1/users   │
         │  │ /api/v1/diagnose│
         │  │ /api/v1/weather │
         │  │ /api/v1/scans   │
         │  │ /api/v1/recom.. │
         │  └─────────────────┤
         │  ┌─────────────────┤
         │  │ TFLite Model    │
         │  │ Inference       │
         │  └─────────────────┤
         │  ┌─────────────────┤
         │  │ PostgreSQL DB   │
         │  └─────────────────┤
         └────────────────────┘
```

### Component Overview

#### Mobile Frontend (Flutter)
- **UI Layer**: Material Design screens using Flutter widgets
- **State Management**: Riverpod for reactive state with providers
- **Navigation**: GoRouter for declarative routing
- **Network**: Dio HTTP client with interceptors for JWT auth and error handling
- **Local Storage**: SQLite (sqflite) for scans, SharedPreferences for prefs, FlutterSecureStorage for tokens
- **ML Inference**: TFLite Flutter for on-device inference (future; MVP uses backend)
- **Device Access**: ImagePicker for camera/gallery, Connectivity for network detection, Location for GPS

#### Backend (FastAPI)
- **Framework**: FastAPI with Uvicorn ASGI server
- **Authentication**: JWT tokens with refresh flow, PBKDF2-SHA256 password hashing
- **API**: RESTful endpoints with Pydantic schemas for request/response validation
- **ML Pipeline**: TFLite or PyTorch model loading, inference, temperature calibration
- **Database**: SQLAlchemy 2.0 ORM with PostgreSQL, Alembic for migrations
- **External APIs**: Open-Meteo for weather, Firebase Admin SDK for push (future)

#### ML Pipeline
- **Model**: Pre-trained MobileNetV3-Large (10-20 disease classes)
- **Format**: TensorFlow Lite (.tflite) with metadata
- **Calibration**: Temperature scaling per class (alpha stored in model metadata)
- **Input**: 224x224 or 256x256 RGB, normalized with ImageNet mean/std
- **Output**: Softmax probabilities + calibrated confidence

---

## Data Models & Database Schema

### Mobile SQLite Schema

#### Table: scans
```sql
CREATE TABLE scans (
  id TEXT PRIMARY KEY,  -- UUID v4
  user_id TEXT NOT NULL,
  image_path TEXT NOT NULL,  -- Local file path (JPEG, EXIF stripped)
  image_hash TEXT NOT NULL,  -- SHA256 for deduplication
  disease_class TEXT,
  disease_name TEXT,
  confidence REAL,
  calibrated_confidence REAL,
  severity TEXT,  -- 'low', 'moderate', 'high'
  recommendations TEXT,  -- JSON array
  model_version TEXT,
  inference_time_ms INTEGER,
  created_at TEXT NOT NULL,  -- ISO 8601
  synced BOOLEAN NOT NULL DEFAULT 0,
  server_scan_id TEXT,  -- Set after backend sync
  sync_attempted_at TEXT,
  sync_error TEXT
);
```

#### Table: auth_tokens
```sql
CREATE TABLE auth_tokens (
  id INTEGER PRIMARY KEY,
  user_id TEXT,
  access_token TEXT NOT NULL,
  refresh_token TEXT,
  expires_at TEXT NOT NULL,  -- ISO 8601
  created_at TEXT NOT NULL
);
```

#### Table: user_prefs
```sql
CREATE TABLE user_prefs (
  id INTEGER PRIMARY KEY,
  key TEXT UNIQUE NOT NULL,
  value TEXT NOT NULL,
  updated_at TEXT NOT NULL
);
-- Example rows:
-- ('farm_name', 'John\'s Farm', '2024-01-15T10:00:00Z')
-- ('crop_type', 'tomato', '2024-01-15T10:00:00Z')
-- ('location_lat', '31.5497', '2024-01-15T10:00:00Z')
-- ('location_lon', '74.3436', '2024-01-15T10:00:00Z')
-- ('timezone', 'Asia/Karachi', '2024-01-15T10:00:00Z')
```

#### Table: cached_weather
```sql
CREATE TABLE cached_weather (
  id INTEGER PRIMARY KEY,
  location_lat REAL NOT NULL,
  location_lon REAL NOT NULL,
  weather_data TEXT NOT NULL,  -- JSON
  fetched_at TEXT NOT NULL,
  expires_at TEXT NOT NULL
);
```

### Backend PostgreSQL Schema

#### Table: users
```sql
CREATE TABLE users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email VARCHAR(255) UNIQUE NOT NULL,
  password_hash VARCHAR(255) NOT NULL,  -- PBKDF2-SHA256
  farm_name VARCHAR(255),
  crop_type VARCHAR(50),  -- e.g., 'tomato', 'potato'
  location_lat FLOAT,  -- Exact (stored encrypted)
  location_lon FLOAT,  -- Exact (stored encrypted)
  location_coarse_lat FLOAT,  -- Coarse-rounded for display
  location_coarse_lon FLOAT,
  timezone VARCHAR(50),
  created_at TIMESTAMP DEFAULT NOW(),
  updated_at TIMESTAMP DEFAULT NOW(),
  last_login_at TIMESTAMP,
  is_active BOOLEAN DEFAULT TRUE
);
```

#### Table: scans
```sql
CREATE TABLE scans (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id),
  scan_uuid UUID NOT NULL UNIQUE,  -- Mobile-generated UUID for idempotence
  disease_class VARCHAR(50) NOT NULL,
  disease_name VARCHAR(100) NOT NULL,
  confidence FLOAT NOT NULL,  -- 0-100
  calibrated_confidence FLOAT NOT NULL,
  severity VARCHAR(20) NOT NULL,  -- 'low', 'moderate', 'high'
  recommendations JSONB NOT NULL,  -- Array of strings
  model_version VARCHAR(20) NOT NULL,
  inference_time_ms INTEGER,
  image_url VARCHAR(500),  -- URL or local file reference
  image_hash VARCHAR(64),  -- SHA256
  metadata JSONB,  -- {device_model, app_version, ...}
  created_at TIMESTAMP DEFAULT NOW(),
  synced_at TIMESTAMP
);
CREATE UNIQUE INDEX scans_scan_uuid ON scans(scan_uuid);  -- Idempotence
```

#### Table: disease_classes
```sql
CREATE TABLE disease_classes (
  id SERIAL PRIMARY KEY,
  class_name VARCHAR(50) UNIQUE NOT NULL,  -- e.g., 'Early_Blight'
  disease_name VARCHAR(100) NOT NULL,  -- e.g., 'Early Blight'
  crop_type VARCHAR(50) NOT NULL,
  description TEXT,
  symptoms TEXT,
  prevention_tips TEXT
);
```

#### Table: recommendations
```sql
CREATE TABLE recommendations (
  id SERIAL PRIMARY KEY,
  disease_class_id INTEGER REFERENCES disease_classes(id),
  severity VARCHAR(20) NOT NULL,  -- 'low', 'moderate', 'high'
  recommendation_text TEXT NOT NULL,
  action_type VARCHAR(50),  -- 'prune', 'water', 'space', 'monitor', etc.
  ordering INTEGER  -- Display order
);
```

#### Table: auth_tokens (Session Management)
```sql
CREATE TABLE auth_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id),
  access_token VARCHAR(500) NOT NULL UNIQUE,
  refresh_token VARCHAR(500) UNIQUE,
  expires_at TIMESTAMP NOT NULL,
  created_at TIMESTAMP DEFAULT NOW()
);
```

---

## API Design

### Request/Response Format

**Base URL**: `http://localhost:8000` (dev) or `https://api.cropcare.app` (prod)  
**Authentication**: JWT Bearer token in `Authorization: Bearer <token>` header  
**Content-Type**: `application/json` or `multipart/form-data` (for image uploads)  
**Error Format**:
```json
{
  "detail": "Error message",
  "status_code": 400,
  "error_code": "INVALID_IMAGE"
}
```

### Authentication Endpoints

#### POST /api/v1/auth/register
**Request**:
```json
{
  "email": "farmer@example.com",
  "password": "SecurePass123!"
}
```
**Response** (201 Created):
```json
{
  "user_id": "123e4567-e89b-12d3-a456-426614174000",
  "email": "farmer@example.com",
  "token": "eyJ0eXAiOiJKV1QiLCJhbGc...",
  "token_expires_in": 86400
}
```
**Errors**: 400 (invalid email/password), 409 (email exists)

#### POST /api/v1/auth/login
**Request**:
```json
{
  "email": "farmer@example.com",
  "password": "SecurePass123!"
}
```
**Response** (200 OK):
```json
{
  "user_id": "123e4567-e89b-12d3-a456-426614174000",
  "token": "eyJ0eXAiOiJKV1QiLCJhbGc...",
  "refresh_token": "eyJ0eXAiOiJSZWZyZXNoIiw...",
  "token_expires_in": 86400
}
```
**Errors**: 401 (invalid credentials)

#### POST /api/v1/auth/refresh
**Request**:
```json
{
  "refresh_token": "eyJ0eXAiOiJSZWZyZXNoIiw..."
}
```
**Response** (200 OK):
```json
{
  "token": "eyJ0eXAiOiJKV1QiLCJhbGc...",
  "token_expires_in": 86400
}
```
**Errors**: 401 (invalid/expired refresh token)

### User Profile Endpoints

#### GET /api/v1/users/profile
**Auth**: Required  
**Response** (200 OK):
```json
{
  "user_id": "123e4567-e89b-12d3-a456-426614174000",
  "email": "farmer@example.com",
  "farm_name": "John's Farm",
  "crop_type": "tomato",
  "location": {
    "lat": 31.5497,
    "lon": 74.3436,
    "coarse_lat": 31.55,
    "coarse_lon": 74.34,
    "name": "Lahore, Pakistan"
  },
  "timezone": "Asia/Karachi",
  "created_at": "2024-01-15T10:00:00Z"
}
```

#### PUT /api/v1/users/profile
**Auth**: Required  
**Request**:
```json
{
  "farm_name": "John's Farm",
  "crop_type": "tomato",
  "location": {
    "lat": 31.5497,
    "lon": 74.3436
  },
  "timezone": "Asia/Karachi"
}
```
**Response** (200 OK): Updated profile object (same as GET)

### Disease Diagnosis Endpoint

#### POST /api/v1/diagnose
**Auth**: Required  
**Request**: multipart/form-data
```
image: <JPEG file>
```
**Response** (200 OK):
```json
{
  "scan_id": "550e8400-e29b-41d4-a716-446655440000",
  "disease_class": "Early_Blight",
  "disease_name": "Early Blight",
  "confidence": 94.5,
  "calibrated_confidence": 92.1,
  "severity": "high",
  "recommendations": [
    "Remove severely affected leaves",
    "Improve air circulation by increasing spacing",
    "Reduce overhead watering; use drip irrigation"
  ],
  "model_version": "v1.0.0",
  "inference_time_ms": 450,
  "timestamp": "2024-01-15T10:30:00Z"
}
```
**Errors**: 
- 400: Invalid image (bad format, too small, etc.)
- 422: Image quality issues (too blurry, etc.)
- 503: Model inference error

### Recommendations Endpoint

#### GET /api/v1/recommendations/{disease_class}
**Auth**: Required  
**Example URL**: `/api/v1/recommendations/Early_Blight`  
**Response** (200 OK):
```json
{
  "disease_class": "Early_Blight",
  "disease_name": "Early Blight",
  "crop_type": "tomato",
  "description": "Fungal disease causing brown lesions on leaves",
  "symptoms": "Dark brown lesions with concentric rings on leaves; spreads in wet conditions",
  "prevention_tips": [
    "Plant resistant varieties",
    "Avoid overhead watering",
    "Increase air circulation",
    "Remove infected leaves promptly"
  ],
  "severity_recommendations": {
    "low": [
      "Monitor leaves weekly",
      "Maintain good air circulation"
    ],
    "moderate": [
      "Remove affected leaves",
      "Increase spacing between plants",
      "Switch to drip irrigation"
    ],
    "high": [
      "Remove severely affected leaves and stems",
      "Implement intensive management practices",
      "Consider consulting an agricultural expert"
    ]
  }
}
```

### Weather & Risk Endpoint

#### GET /api/v1/weather?lat=31.55&lon=74.34
**Auth**: Required  
**Parameters**: 
- `lat`: Coarse-rounded latitude (0.1 degree precision)
- `lon`: Coarse-rounded longitude (0.1 degree precision)

**Response** (200 OK):
```json
{
  "location": {
    "lat": 31.55,
    "lon": 74.34,
    "name": "Lahore, Pakistan"
  },
  "current": {
    "temp": 28,
    "humidity": 82,
    "condition": "Partly Cloudy",
    "wind_speed": 5,
    "rainfall_mm": 0,
    "timestamp": "2024-01-15T10:30:00Z"
  },
  "forecast_7_days": [
    {
      "date": "2024-01-15",
      "high_temp": 30,
      "low_temp": 20,
      "humidity": 85,
      "rainfall_mm": 5,
      "condition": "Rainy",
      "disease_risk": "high",
      "risk_reason": "High humidity (85%) + warm temp (20-30°C) = ideal for Early Blight",
      "affected_diseases": ["Early_Blight", "Late_Blight"]
    },
    {
      "date": "2024-01-16",
      "high_temp": 32,
      "low_temp": 22,
      "humidity": 70,
      "rainfall_mm": 0,
      "condition": "Sunny",
      "disease_risk": "low",
      "risk_reason": "Low humidity + high temp = unfavorable for disease",
      "affected_diseases": []
    }
    // ... 5 more days
  ]
}
```

### Scans History Endpoints

#### GET /api/v1/scans?limit=20&offset=0
**Auth**: Required  
**Query Parameters**: 
- `limit`: Items per page (default 20, max 100)
- `offset`: Pagination offset (default 0)

**Response** (200 OK):
```json
{
  "scans": [
    {
      "scan_id": "550e8400-e29b-41d4-a716-446655440000",
      "disease_class": "Early_Blight",
      "disease_name": "Early Blight",
      "confidence": 94.5,
      "timestamp": "2024-01-15T10:30:00Z",
      "image_url": "/api/v1/scans/550e8400-e29b-41d4-a716-446655440000/image"
    }
    // ... more scans
  ],
  "total": 150,
  "limit": 20,
  "offset": 0
}
```

#### POST /api/v1/scans (Sync Endpoint)
**Auth**: Required  
**Request**:
```json
{
  "scan_uuid": "550e8400-e29b-41d4-a716-446655440000",
  "disease_class": "Early_Blight",
  "disease_name": "Early Blight",
  "confidence": 94.5,
  "calibrated_confidence": 92.1,
  "severity": "high",
  "recommendations": ["Remove affected leaves", ...],
  "model_version": "v1.0.0",
  "inference_time_ms": 450,
  "image_hash": "abc123def456...",
  "timestamp": "2024-01-15T10:30:00Z"
}
```
**Response** (201 Created):
```json
{
  "scan_id": "550e8400-e29b-41d4-a716-446655440001",
  "scan_uuid": "550e8400-e29b-41d4-a716-446655440000",
  "synced": true,
  "server_scan_id": "550e8400-e29b-41d4-a716-446655440001"
}
```
**Idempotence**: If same `scan_uuid` submitted twice, returns 200 OK with existing server_scan_id

---

## Mobile Architecture

### Project Structure

```
mobile/
├── lib/
│   ├── main.dart
│   ├── app/
│   │   ├── app.dart                 # App widget, theme, routing config
│   │   └── routes/
│   │       └── routes.dart          # GoRouter definitions
│   ├── core/
│   │   ├── constants/
│   │   │   ├── api_endpoints.dart
│   │   │   ├── ui_constants.dart
│   │   │   └── config.dart
│   │   ├── utils/
│   │   │   ├── image_quality_validator.dart
│   │   │   ├── date_formatter.dart
│   │   │   └── exception_handler.dart
│   │   └── extensions/
│   │       ├── string_extension.dart
│   │       └── widget_extension.dart
│   ├── data/
│   │   ├── datasources/
│   │   │   ├── local/
│   │   │   │   ├── auth_local_datasource.dart
│   │   │   │   ├── scan_local_datasource.dart
│   │   │   │   └── sqlite_service.dart
│   │   │   └── remote/
│   │   │       ├── auth_remote_datasource.dart
│   │   │       ├── diagnosis_remote_datasource.dart
│   │   │       ├── weather_remote_datasource.dart
│   │   │       └── http_client.dart
│   │   ├── models/
│   │   │   ├── auth_model.dart
│   │   │   ├── user_model.dart
│   │   │   ├── scan_model.dart
│   │   │   ├── diagnosis_model.dart
│   │   │   ├── weather_model.dart
│   │   │   └── recommendation_model.dart
│   │   └── repositories/
│   │       ├── auth_repository.dart
│   │       ├── user_repository.dart
│   │       ├── scan_repository.dart
│   │       ├── diagnosis_repository.dart
│   │       ├── weather_repository.dart
│   │       └── recommendation_repository.dart
│   ├── domain/
│   │   └── entities/
│   │       ├── auth_entity.dart
│   │       ├── user_entity.dart
│   │       ├── scan_entity.dart
│   │       ├── diagnosis_entity.dart
│   │       ├── weather_entity.dart
│   │       └── recommendation_entity.dart
│   ├── presentation/
│   │   ├── providers/
│   │   │   ├── auth_provider.dart
│   │   │   ├── user_provider.dart
│   │   │   ├── scan_provider.dart
│   │   │   ├── weather_provider.dart
│   │   │   ├── connectivity_provider.dart
│   │   │   └── sync_provider.dart
│   │   ├── screens/
│   │   │   ├── auth/
│   │   │   │   ├── login_screen.dart
│   │   │   │   ├── register_screen.dart
│   │   │   │   └── widgets/
│   │   │   ├── onboarding/
│   │   │   │   ├── profile_setup_screen.dart
│   │   │   │   └── widgets/
│   │   │   ├── home/
│   │   │   │   ├── dashboard_screen.dart
│   │   │   │   ├── history_screen.dart
│   │   │   │   ├── weather_screen.dart
│   │   │   │   ├── profile_screen.dart
│   │   │   │   └── widgets/
│   │   │   │       ├── weather_widget.dart
│   │   │   │       ├── disease_risk_gauge.dart
│   │   │   │       ├── recent_scans_list.dart
│   │   │   │       └── sync_status_indicator.dart
│   │   │   ├── scanner/
│   │   │   │   ├── leaf_scanner_screen.dart
│   │   │   │   ├── image_preview_screen.dart
│   │   │   │   └── widgets/
│   │   │   │       ├── camera_preview.dart
│   │   │   │       ├── quality_feedback_overlay.dart
│   │   │   │       └── camera_buttons.dart
│   │   │   └── diagnosis/
│   │   │       ├── diagnosis_result_screen.dart
│   │   │       └── widgets/
│   │   │           ├── disease_card.dart
│   │   │           ├── confidence_gauge.dart
│   │   │           └── recommendations_list.dart
│   │   └── widgets/
│   │       ├── common/
│   │       │   ├── loading_indicator.dart
│   │       │   ├── error_dialog.dart
│   │       │   ├── app_button.dart
│   │       │   └── app_text_field.dart
│   │       └── layouts/
│   │           ├── main_scaffold.dart
│   │           └── bottom_nav_bar.dart
│   └── ml/
│       ├── tflite_service.dart       # TFLite model loading (future)
│       └── image_processor.dart      # Image preprocessing
├── pubspec.yaml
└── analysis_options.yaml
```

### State Management with Riverpod

**Pattern**: Family modifiers for parameterized providers, AsyncValue for async operations

```dart
// User auth state
final authNotifierProvider = StateNotifierProvider<AuthNotifier, AuthState>(
  (ref) => AuthNotifier(ref.watch(authRepositoryProvider)),
);

// User profile state
final userProfileProvider = FutureProvider<UserEntity>((ref) async {
  final authState = ref.watch(authNotifierProvider);
  return authState.maybeWhen(
    authenticated: (user) => user,
    orElse: () => throw Exception('Not authenticated'),
  );
});

// Weather with caching
final weatherProvider = FutureProvider.family<WeatherEntity, (double, double)>(
  (ref, location) async {
    final repo = ref.watch(weatherRepositoryProvider);
    return repo.getWeatherForecast(location.$1, location.$2);
  },
);

// Scans with pagination
final scansProvider = FutureProvider.family<List<ScanEntity>, int>(
  (ref, page) async {
    final repo = ref.watch(scanRepositoryProvider);
    return repo.getScans(limit: 20, offset: page * 20);
  },
);

// Connectivity listener
final connectivityProvider = StreamProvider<ConnectivityStatus>((ref) {
  return Connectivity().onConnectivityChanged
      .map((result) => result.contains(ConnectivityResult.none) 
          ? ConnectivityStatus.offline 
          : ConnectivityStatus.online);
});

// Sync service
final syncServiceProvider = Provider<SyncService>((ref) {
  final scanRepo = ref.watch(scanRepositoryProvider);
  final connectivity = ref.watch(connectivityProvider);
  return SyncService(scanRepo, connectivity);
});
```

### Navigation with GoRouter

```dart
final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/login',
    routes: [
      GoRoute(
        path: '/login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/profile-setup',
        builder: (context, state) => const ProfileSetupScreen(),
      ),
      ShellRoute(
        builder: (context, state, child) => MainScaffold(child: child),
        routes: [
          GoRoute(
            path: '/home',
            builder: (context, state) => const DashboardScreen(),
          ),
          GoRoute(
            path: '/scanner',
            builder: (context, state) => const LeafScannerScreen(),
          ),
          GoRoute(
            path: '/diagnosis/:scanId',
            builder: (context, state) {
              final scanId = state.pathParameters['scanId']!;
              return DiagnosisResultScreen(scanId: scanId);
            },
          ),
          GoRoute(
            path: '/weather',
            builder: (context, state) => const WeatherScreen(),
          ),
          GoRoute(
            path: '/history',
            builder: (context, state) => const HistoryScreen(),
          ),
          GoRoute(
            path: '/profile',
            builder: (context, state) => const ProfileScreen(),
          ),
        ],
      ),
    ],
  );
});
```

### HTTP Client with Interceptors

```dart
final httpClientProvider = Provider<DioHttpClient>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: const String.fromEnvironment('API_BASE_URL', 
          defaultValue: 'http://localhost:8000'),
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
    ),
  );

  // JWT auth interceptor
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await ref.read(tokenStorageProvider).getToken();
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        return handler.next(options);
      },
      onError: (error, handler) async {
        if (error.response?.statusCode == 401) {
          // Refresh token logic
          await ref.read(authNotifierProvider.notifier).refreshToken();
        }
        return handler.next(error);
      },
    ),
  );

  return DioHttpClient(dio);
});
```

---

## Backend Architecture

### Project Structure

```
backend/
├── app/
│   ├── __init__.py
│   ├── main.py                      # FastAPI app initialization
│   ├── api/
│   │   ├── __init__.py
│   │   ├── deps.py                  # Dependency injection (DB session, current user)
│   │   └── routes/
│   │       ├── __init__.py
│   │       ├── auth.py              # /api/v1/auth/*
│   │       ├── users.py             # /api/v1/users/*
│   │       ├── diagnosis.py         # /api/v1/diagnose
│   │       ├── recommendations.py   # /api/v1/recommendations/*
│   │       ├── weather.py           # /api/v1/weather
│   │       └── scans.py             # /api/v1/scans
│   ├── core/
│   │   ├── __init__.py
│   │   ├── config.py                # Settings, environment variables
│   │   └── security.py              # JWT, password hashing, Fernet encryption
│   ├── db/
│   │   ├── __init__.py
│   │   ├── session.py               # SQLAlchemy session management
│   │   ├── models.py                # ORM models (User, Scan, etc.)
│   │   └── types.py                 # Custom column types
│   ├── schemas.py                   # Pydantic request/response schemas
│   └── services/
│       ├── __init__.py
│       ├── auth_service.py          # Auth logic, password hashing, JWT
│       ├── user_service.py          # User profile management
│       ├── diagnosis_service.py     # Model inference, calibration
│       ├── weather_service.py       # OpenMeteo API integration
│       ├── recommendation_service.py # Disease recommendations
│       ├── sync_service.py          # Idempotent scan sync
│       └── risk_model.py            # Rule-based disease risk calculation
├── alembic/
│   ├── env.py
│   ├── script.py.mako
│   └── versions/
│       └── 0001_initial.py
├── tests/
│   ├── __init__.py
│   ├── conftest.py                  # Pytest fixtures
│   ├── test_auth.py
│   ├── test_diagnosis.py
│   ├── test_weather.py
│   └── test_sync.py
├── Dockerfile
├── requirements.txt
└── alembic.ini
```

### Key Service Classes

#### AuthService
```python
class AuthService:
    def register(email: str, password: str) -> User:
        """Register new user with PBKDF2-SHA256 hashing"""
    
    def login(email: str, password: str) -> (User, str, str):
        """Login and return user, JWT token, refresh token"""
    
    def verify_token(token: str) -> User:
        """Verify JWT token and return user"""
    
    def refresh_token(refresh_token: str) -> str:
        """Issue new JWT token"""
```

#### DiagnosisService
```python
class DiagnosisService:
    def __init__(self, model_path: str):
        self.model = self._load_tflite_model(model_path)
        self.calibration_params = self._load_calibration()
    
    def infer(image_bytes: bytes, crop_type: str) -> DiagnosisResult:
        """
        1. Validate image format and size
        2. Preprocess: resize, normalize
        3. Inference via TFLite
        4. Apply temperature calibration
        5. Return diagnosis with recommendations
        """
    
    def _apply_temperature_calibration(logits, crop_type):
        """Apply temperature scaling per disease class"""
```

#### WeatherService
```python
class WeatherService:
    async def get_weather_forecast(lat: float, lon: float) -> WeatherForecast:
        """
        1. Fetch from Open-Meteo API
        2. Calculate disease risk per day (rule-based)
        3. Cache for 5 minutes
        4. Return with risk reasons
        """
    
    def calculate_disease_risk(day_forecast, crop_type) -> RiskLevel:
        """Apply risk rules: temp, humidity, rainfall, days since rain"""
```

#### SyncService
```python
class SyncService:
    def sync_scan(scan_uuid: UUID, diagnosis_result: dict) -> ScanResponse:
        """
        1. Check if scan_uuid exists (idempotence)
        2. If exists: return existing server_scan_id
        3. If new: Create scan record, return new server_scan_id
        """
```

---

## Implementation Details

### Image Quality Validation (Mobile)

```dart
class ImageQualityValidator {
  static const minResolution = 400;
  static const maxBlurVariance = 100;  // Laplacian variance threshold
  static const minLeafCoverage = 0.2;  // 20% of frame
  static const maxLeafCoverage = 0.8;  // 80% of frame
  
  static Future<ValidationResult> validate(File imageFile) async {
    final image = await decodeImageFromList(await imageFile.readAsBytes());
    
    final resolution = image.width * image.height;
    if (resolution < minResolution * minResolution) {
      return ValidationResult.failed('Image too small');
    }
    
    final bluriness = await _detectBlur(image);
    if (bluriness > maxBlurVariance) {
      return ValidationResult.failed('Image is blurry');
    }
    
    final brightness = await _detectBrightness(image);
    if (brightness < 50 || brightness > 200) {
      return ValidationResult.failed('Image too dark or overexposed');
    }
    
    final leafCoverage = await _estimateLeafCoverage(image);
    if (leafCoverage < minLeafCoverage || leafCoverage > maxLeafCoverage) {
      return ValidationResult.failed('Frame entire leaf in center');
    }
    
    return ValidationResult.success();
  }
}
```

### Idempotent Sync Pattern

```dart
class ScanRepository {
  Future<void> syncPendingScan(LocalScan scan) async {
    final response = await http.post(
      '/api/v1/scans',
      body: {
        'scan_uuid': scan.id,  // Mobile-generated UUID
        'disease_class': scan.diseaseClass,
        // ... other fields
      },
    );
    
    // Update local record with server_scan_id
    await _db.update(
      'scans',
      {'server_scan_id': response['server_scan_id'], 'synced': true},
      where: 'id = ?',
      whereArgs: [scan.id],
    );
  }
}
```

### Temperature Calibration

```python
def apply_temperature_calibration(logits: np.ndarray, temp_alpha: float) -> np.ndarray:
    """Apply temperature scaling to logits before softmax"""
    calibrated_logits = logits / temp_alpha
    probabilities = softmax(calibrated_logits)
    return probabilities * 100  # Return as 0-100%
```

---

## Security Considerations

### Authentication Flow
1. Mobile stores JWT in FlutterSecureStorage (platform-specific: Android Keystore)
2. All requests include `Authorization: Bearer <token>` header
3. Backend validates JWT signature and expiry
4. Refresh token used to obtain new JWT (optional for MVP: re-login after expiry)
5. Logout clears local token and backend invalidates session

### Image & Location Privacy
- EXIF stripped before local storage
- GPS coordinates coarse-rounded to 0.1 degree (~11 km) for weather queries
- Exact coordinates encrypted with Fernet on backend (key in environment)
- No PII in logs

### Password Security
- PBKDF2-SHA256 with 310k iterations (OWASP 2024 recommendation)
- Minimum 8 characters, 1 uppercase, 1 lowercase, 1 number, 1 special character
- Never logged, never sent in plaintext
- Transmitted only over HTTPS

### HTTPS & Certificate Pinning
- All API calls: HTTPS only (enforced at backend)
- Certificate pinning: Optional for MVP, recommended for production

---

## Performance Optimization

### Mobile
- Image compression: JPEG quality 85-90 for local storage, 75 for transmission
- Lazy loading: Widgets load data only when visible
- Pagination: Scans loaded 20 at a time, infinite scroll
- Caching: Weather cached 5 min, tokens in memory, images on disk

### Backend
- Database indexing: `unique_scan_uuid`, `user_id` on scans table
- Connection pooling: SQLAlchemy pooling for PostgreSQL
- Model caching: Load TFLite model once on startup
- API rate limiting: Optional future enhancement

### ML Inference
- Quantized TFLite model: int8 quantization for <50MB size
- Input preprocessing: Vectorized NumPy operations
- Batch inference: Optional future for multiple images
- Hardware acceleration: NNAPI on Android, Metal on iOS (future)

---

## Testing Strategy

### Unit Tests
- Password hashing and verification
- JWT token generation and validation
- Temperature calibration logic
- Disease risk calculation

### Integration Tests
- Auth flow (register, login, refresh)
- Scan submission and sync (idempotence)
- Weather API integration
- Database transactions

### E2E Tests
- Full user journey: register → scan → diagnosis → sync
- Offline scan and sync when online
- Error handling (network, model failure)

---

## Deployment & Scaling

### Local Development
- Docker Compose: PostgreSQL + FastAPI
- Flutter emulator or physical Android device
- Environment file (.env) for API_BASE_URL and secrets

### Future Deployment
- Backend: Cloud VMs (AWS EC2, Google Compute) with auto-scaling
- Database: Managed PostgreSQL (AWS RDS, Google Cloud SQL)
- Image Storage: S3 or Google Cloud Storage
- Mobile: Play Store (Android), App Store (iOS)
- CI/CD: GitHub Actions or similar for automated builds

