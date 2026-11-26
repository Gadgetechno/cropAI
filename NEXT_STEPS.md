# CropCare AI - Next Steps (Phases 6-7)

**Current Status**: 80/106 story points complete (75%)  
**Timeline**: 5-6 days used, 9-15 days remaining  
**Remaining Work**: 26 story points (Phases 6-7)

---

## Phase 6: State Management & Navigation (10 pts)

**Status**: ✅ **ALREADY IMPLEMENTED IN PHASE 5**

The mobile app already has:
- ✅ Riverpod providers for all state (auth, weather, scans, risk, etc.)
- ✅ GoRouter with 9 routes and proper redirects
- ✅ Offline sync service with automatic trigger
- ✅ Proper invalidation and refresh logic

**No additional work needed** - framework ready for integration testing.

---

## Phase 7: Integration & Polish (16 pts, 2-3 days)

### I1: End-to-End Integration Test (3 pts)

**Objective**: Test complete user journey on real Android device

**Tasks**:
1. Set up test backend (locally or staging server)
2. Build Flutter APK with correct API_BASE_URL
3. Test user flow:
   - Register new account
   - Set up farm profile
   - Capture leaf image
   - View diagnosis result
   - Check weather forecast
   - View risk alerts
   - Scan history with sync
4. Verify all API calls succeed
5. Performance targets met:
   - Diagnosis inference: < 500ms
   - API response: < 1s
   - UI transitions: < 100ms
6. Record demo video or test script

**Files to Update**:
- Mobile app build config (API_BASE_URL)
- Backend configuration (staging mode)

**Effort**: Medium - requires device setup

---

### I2: Error Handling & Edge Cases (3 pts)

**Objective**: Verify error scenarios work correctly

**Test Cases**:
- ✅ Network offline
  - Start app, turn off WiFi
  - Scan leaf, should save locally
  - Reconnect, should auto-sync
- ✅ Model failure
  - Backend returns 503
  - App shows "Service temporarily unavailable"
  - User can retry
- ✅ Invalid image
  - Backend returns 400 (invalid image)
  - App shows validation error
- ✅ Blurry image
  - App warns before submit
  - User can override
- ✅ Duplicate scan
  - Submit same scan twice (network retry)
  - Should not create duplicate on backend
- ✅ Unauthorized (401)
  - Token expires
  - App clears token, redirects to login
- ✅ SQLite corruption
  - App resets local cache on error
  - Re-downloads from backend

**Tests**:
- Automated tests for key scenarios (already have 12 error handling tests)
- Manual testing on device for UX

**Effort**: Low - mostly manual testing

---

### I3: Performance Optimization (3 pts)

**Objective**: Ensure targets are met

**Targets**:
- ✅ Model inference: < 500ms (p95: 300ms)
- ✅ API response: < 1s (p95), < 2s (p99)
- ✅ UI transitions: < 100ms
- ✅ App cold start: < 2s
- ✅ Memory usage: < 150MB on start, < 250MB peak
- ✅ No jank (dropped frames) in scrolling

**Profiling**:
1. Run Flutter DevTools profiler
2. Check for bottlenecks:
   - Image compression (resize to 500KB)
   - Lazy loading (load screens on demand)
   - Caching (weather, risk forecasts)
   - Database indexing (already optimized)
3. Optimize if needed:
   - Image compression settings
   - Load times
   - Memory footprint

**Tools**:
- Flutter DevTools (Performance tab)
- `time` command for backend profiling
- Android Profiler for memory

**Effort**: Low-Medium

---

### I4: UI/UX Polish & Design Alignment (4 pts)

**Objective**: Match showcase design exactly

**Design Spec**:
- Colors: Green (#2D7A3F primary), Orange (#F39C12 warning), Red (#E74C3C alert)
- Typography: Roboto sans-serif
- Spacing: 8dp/16dp/24dp base units
- Border radius: 8dp for cards, 4dp for buttons
- Touch targets: 48dp minimum

**Checklist**:
- ✅ Colors applied consistently
- ✅ Typography correct (font sizes, weights)
- ✅ Spacing/padding matches design
- ✅ Icons (Material Design + custom)
- ✅ Responsive layout (4.5"-6.5" screens)
- ✅ Accessibility (WCAG AA text contrast)
- ✅ Animations smooth (100-300ms)
- ✅ No hardcoded colors/spacing (use theme)

**Screens to Polish**:
1. Login/Register screen
2. Profile setup
3. Dashboard
4. Camera interface + guidance
5. Diagnosis result
6. Weather forecast
7. Scan history
8. Alerts

**Files**:
- `lib/core/theme.dart` - Already configured ✅
- Individual screen widgets

**Effort**: Medium - mostly refinement

---

### I5: Documentation & README (2 pts)

**Objective**: Document setup and usage

**Files to Create**:
1. `README.md` (project overview)
   - Features
   - Tech stack
   - Quick start
   - Architecture diagram
2. `SETUP.md` (developer setup)
   - Backend installation
   - Mobile build instructions
   - API_BASE_URL configuration
3. `API.md` (API reference)
   - Endpoint documentation
   - Error codes
   - Request/response examples
4. `ARCHITECTURE.md` (design overview)
   - Backend architecture
   - Mobile architecture
   - Database schema
5. `TROUBLESHOOTING.md`
   - Common issues
   - Debug mode
   - Log analysis

**Effort**: Low - mostly copying from existing docs

---

### I6: Demo Preparation (1 pt)

**Objective**: Make demo polished and smooth

**Setup**:
1. Create demo user account (backend)
2. Pre-load sample data:
   - Demo farm with known location
   - Sample leaf images (healthy + diseased)
   - 10 disease classes with recommendations
3. Create demo script:
   - Step-by-step walkthrough
   - Expected results at each step
   - Fallback if real API fails
4. Optional: Mock weather service for consistency

**Demo Flow**:
1. Launch app (pre-registered demo account available)
2. Login with credentials
3. View dashboard (shows farm, weather, risk)
4. Capture leaf image (or use gallery)
5. View diagnosis result
6. Check weather forecast
7. View scan history
8. Show offline capability (optional)

**Testing**:
- Run demo on Android device (physical or emulator)
- Verify all flows work smoothly
- Measure response times
- Record 2-3 minute demo video (optional)

**Effort**: Low - mostly scripting

---

## Priority Roadmap

### Must-Do (Critical Path)
1. **I1: End-to-End Integration** (3 pts) - Verify everything works
2. **I3: Performance** (3 pts) - Ensure targets met
3. **I4: UI Polish** (4 pts) - Look professional

**Timeline**: 2 days

### Nice-to-Have (Time Permitting)
4. **I2: Error Handling** (3 pts) - Robustness
5. **I5: Documentation** (2 pts) - Maintainability
6. **I6: Demo** (1 pt) - Presentation

**Timeline**: 1 day

---

## Success Criteria

### Must Achieve
- ✅ App compiles without errors
- ✅ App launches on Android device
- ✅ User can register and login
- ✅ Leaf scanning works
- ✅ Diagnosis result displays correctly
- ✅ Weather forecast shows
- ✅ App syncs offline scans
- ✅ Error messages show correctly
- ✅ No crashes or unhandled exceptions
- ✅ Performance targets met

### Nice-to-Have
- ✅ Demo video recorded
- ✅ Documentation complete
- ✅ All edge cases tested
- ✅ App styled perfectly
- ✅ Performance profiled and optimized

---

## Implementation Tips

### Backend Staging
```bash
# Set up staging environment
export CROPCARE_ENV=staging
export CROPCARE_DATABASE_URL=postgresql://...
export CROPCARE_JWT_SIGNING_KEY=<strong-random-key>
export CROPCARE_WEATHER_PROVIDER=open_meteo  # or demo
python backend/app/main.py
```

### Mobile Build
```bash
# Debug build (local backend)
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000

# Release build (production backend)
flutter build apk --release --dart-define=API_BASE_URL=https://api.example.org
```

### Testing
```bash
# Run all tests
flutter test

# Run specific test
flutter test test/api_error_handling_test.dart

# Profile app
flutter run --profile
```

---

## Questions to Resolve

1. **Real ML Model**: Should we integrate actual TFLite model or keep mock?
   - Current: Mock (returns consistent test data)
   - Option: Download pre-trained MobileNetV3-Large
2. **Firebase Setup**: Deploy push notifications or disable for demo?
   - Current: Optional (graceful fallback if not configured)
3. **Backend URL**: Local development or cloud staging?
   - Current: Configured for local emulator (10.0.2.2:8000)
4. **Demo Data**: Pre-populate database or capture live?
   - Option: Create API endpoint to seed demo data

---

## Timeline Estimate

| Phase | Tasks | Effort | Timeline |
|-------|-------|--------|----------|
| **6** | Navigation/State | ✅ Done | 0 days |
| **7a** | Integration + Performance | I1, I3 | 1-2 days |
| **7b** | Polish | I4 | 0.5 day |
| **7c** | Documentation + Demo | I2, I5, I6 | 0.5-1 day |
| **Total** | 26 pts | Medium | **2-3 days** |

**Expected Completion**: Day 8-9 of sprint (remaining 6-11 days for fixes/review)

---

## Next Command

Ready to continue implementation? Choose one:

```bash
# Start integration testing
# 1. Build APK with staging backend URL
# 2. Test on Android device
# 3. Document results

# Or start UI polish
# 1. Compare screens to design spec
# 2. Refine colors, spacing, fonts
# 3. Test on multiple device sizes

# Or start documentation
# 1. Write README.md
# 2. Write SETUP.md
# 3. Write API.md
```

**Recommendation**: Start with **I1 (Integration Testing)** to identify any issues early, then do **I3 (Performance)** and **I4 (UI Polish)** in parallel.
