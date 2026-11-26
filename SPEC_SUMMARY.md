# CropCare AI - Spec Summary

## Project Status: ✅ Spec Complete - Ready for Implementation

**Branch**: `app-rahul`  
**Created**: Phase 1 of Spec (Requirements, Design, Tasks)  
**Timeline**: 3-4 weeks (15-20 working days) for polished demo

---

## What's Been Completed

### 1. ✅ Requirements Document (`requirements.md`)
**Status**: Complete and committed  
**Content**:
- 12 user stories covering core workflows (auth, scanning, diagnosis, weather, history, offline sync)
- 10 API endpoints with request/response specifications
- 9 mobile screens with descriptions and interactions
- Non-functional requirements (performance, security, offline, database, ML model)
- 12 success criteria for demo validation
- Assumptions and out-of-scope items

**Key Metrics from Requirements**:
- Model inference: < 500ms
- API response: < 1s (p95)
- Dashboard: Shows weather, disease risk, recent scans
- Diagnosis result: Confidence scores + actionable recommendations
- Offline support: Full scan capture + local sync when online
- 7-day weather forecast with disease risk alerts

---

### 2. ✅ Design Document (`design.md`)
**Status**: Complete and committed  
**Content**:
- System architecture diagram (mobile, backend, ML inference layers)
- Database schemas:
  - Mobile: SQLite (scans, auth_tokens, user_prefs, cached_weather)
  - Backend: PostgreSQL (users, scans, disease_classes, recommendations, auth_tokens)
- Complete API design (10 endpoints with full request/response examples)
- Mobile architecture:
  - Project structure (data/domain/presentation/core layers)
  - Riverpod state management with 7+ providers
  - GoRouter navigation with 9 screens
  - HTTP client with JWT interceptor
- Backend architecture:
  - FastAPI routes, services, database models
  - Authentication service (PBKDF2-SHA256, JWT)
  - Diagnosis service (TFLite inference, temperature calibration)
  - Weather service (Open-Meteo API, 5-min caching)
  - Risk model (rule-based disease risk calculation)
- Security implementation (JWT, encryption, image privacy, location privacy)
- Performance optimization strategies
- Testing strategy (unit, integration, E2E)

---

### 3. ✅ Implementation Tasks (`tasks.md`)
**Status**: Complete and committed  
**Content**:
- 40 actionable implementation tasks organized by phase:
  - **Phase 1** (B1-B3): Backend Foundation (11 points, 2-3 days)
  - **Phase 2** (B4-B7): ML & Diagnosis (12 points, 2-3 days)
  - **Phase 3** (B8-B10): Weather & Risk (9 points, 1-2 days)
  - **Phase 4** (B11-B13): Sync & Polish (6 points, 1 day)
  - **Phase 5** (M1-M12): Mobile Core Features (42 points, 5-6 days)
  - **Phase 6** (M13-M15): State Management & Navigation (10 points, 2 days)
  - **Phase 7** (I1-I6): Integration & Polish (16 points, 2-3 days)
- Each task includes:
  - Objective
  - Acceptance criteria (checklist)
  - Story points (1-13 scale)
  - Dependencies
  - Implementation notes
- Effort summary table (106 total points, 15-20 day sprint)
- Task dependency map (visual)
- Priority & phasing guidance
- Critical path identification

---

## How to Use These Specs

### For Developers
1. **Start with requirements.md**: Understand what needs to be built
2. **Review design.md**: Learn the technical architecture and API contracts
3. **Pick up tasks from tasks.md**: Follow the phase breakdown, start with Phase 1 (Backend)
4. **Dependencies**: Check task dependencies before starting; complete blockers first
5. **Acceptance Criteria**: Each task has a clear checklist—mark complete only when all criteria met

### For Project Management
1. **Timeline**: 15-20 working days for 1 developer (or proportionally faster with more people)
2. **Pacing**: 10-15 story points per week = on-track delivery
3. **Milestones**:
   - End of Phase 1 (Day 2-3): Backend auth, database ready
   - End of Phase 2 (Day 4-6): Model inference working
   - End of Phase 4 (Day 6-9): Backend complete, ready for mobile integration
   - End of Phase 5 (Day 11-15): Mobile screens complete
   - End of Phase 7 (Day 15-20): Full integration, demo ready
4. **Demo Readiness**: Task I6 covers demo preparation

### For Stakeholders/Reviewers
1. **Features**: Check requirements.md for user stories and success criteria
2. **Architecture**: Review design.md for system design decisions
3. **Demo Script**: Found in Task I6 (demo preparation)
4. **Performance Goals**: Check requirements.md → Non-Functional Requirements

---

## Key Design Decisions

### Backend
- **Framework**: FastAPI (async, automatic OpenAPI docs)
- **Authentication**: JWT + PBKDF2-SHA256 (industry standard)
- **Database**: PostgreSQL (production-ready) + SQLAlchemy ORM
- **ML Model**: Pre-trained TensorFlow Lite MobileNetV3-Large (not custom training in MVP)
- **Calibration**: Temperature scaling (alpha per disease class)
- **Weather**: Open-Meteo (free, no auth required, 7-day forecast)
- **Disease Risk**: Rule-based (not ML; easier to debug and explain)

### Mobile
- **Framework**: Flutter (3.24.5+) with Dart 3.5+
- **State Management**: Riverpod (reactive, type-safe)
- **Navigation**: GoRouter (declarative routing)
- **Local Storage**: SQLite (sqflite) + SharedPreferences + FlutterSecureStorage
- **Network**: Dio (HTTP client with interceptors for JWT auth)
- **Image Handling**: image_picker + local quality validation
- **Offline**: Full offline support for scanning; sync when online (idempotent via UUID)

### Database Design
- **Idempotence**: Scan UUID (mobile-generated) for deduplication on backend
- **Indexing**: scan_uuid, user_id, created_at for query performance
- **Privacy**: Location coarse-rounding + Fernet encryption for exact coordinates

### Security
- **Passwords**: PBKDF2-SHA256, 310k iterations (OWASP 2024 recommendation)
- **Tokens**: JWT 24-hour expiry, refresh token flow (optional for MVP)
- **Image Privacy**: EXIF stripped, metadata encrypted
- **Location Privacy**: Coarse-rounded to ~11 km (0.1 degree) for weather queries
- **Communication**: HTTPS only (enforced at backend)

### Performance
- **Target Metrics**:
  - Model inference: < 500ms (p95: 300ms)
  - API response: < 1s (p95), < 2s (p99)
  - App cold start: < 2s
  - Memory: < 150MB normal, < 250MB peak
- **Optimization**:
  - Image compression (JPEG 85-90 local, 75 transmission)
  - Database indexing (scan_uuid, user_id)
  - API rate limiting (future)
  - Model quantization (int8 TFLite for <50MB)

---

## Critical Path (What Must Be Done First)

**Without these, nothing else works:**

1. ✅ **B1**: Database schema + migrations (B1) → Core data model
2. ✅ **B2**: Authentication service (B2) → User login
3. ✅ **B4**: TFLite model loading (B4) → Inference capability
4. ✅ **B6**: Diagnosis endpoint (B6) → Core feature
5. ✅ **B11**: Scan sync endpoint (B11) → Persist results

**Then parallel development**:
- Mobile auth screens (M4) + user profile (M5) + dashboard (M6)
- Leaf scanner (M7) + diagnosis results (M9)
- State management (M13) + navigation (M14)
- Integration (I1) + polish (I4)

---

## Risks & Mitigations

| Risk | Likelihood | Impact | Mitigation |
|------|-----------|--------|-----------|
| TFLite model unavailable | Low | High | Download pre-trained model early (Task B4); have backup source (Hugging Face) |
| Image quality validation too strict | Medium | Medium | Test with real leaf images, iteratively adjust thresholds (Task M8) |
| Offline sync failures | Medium | Medium | Comprehensive error handling (Task I2), retry logic with backoff |
| Performance target miss | Medium | Medium | Profile early (Task I3), optimize bottlenecks incrementally |
| API schema changes | Low | Medium | Use versioning (/api/v1/), document breaking changes |
| SQLite corruption | Low | Medium | Implement recovery (reset cache) in Task I2 |

---

## Opportunities for Future Enhancement

### MVP+ (After polished demo)
- Push notifications (Firebase, infrastructure in place)
- Custom ML model training UI
- Multi-language support
- Advanced analytics dashboard
- Recommendation system (ML-based)

### Production (After MVP+)
- Multi-platform iOS support
- Hardware acceleration (NNAPI, Metal)
- Cloud deployment (AWS, GCP)
- Subscription/payments
- Farmer community features
- Real-time collaborative features

---

## File References

**Specification Files** (on `app-rahul` branch):
- `requirements.md` - 166 lines, user stories, functional/non-functional requirements
- `design.md` - 1066 lines, architecture, API contracts, database schemas, code patterns
- `tasks.md` - 862 lines, 40 actionable tasks with acceptance criteria

**Existing Project Files**:
- `backend/` - FastAPI backend structure (pre-existing)
- `mobile/` - Flutter project structure (pre-existing)
- `ml/` - ML training pipeline (pre-existing)
- `shared/` - Shared configs (label maps, disease rules)

---

## Next Steps

### For Implementation
1. **Day 1**: Read all three spec files (requirements, design, tasks)
2. **Day 2**: Start Task B1 (database schema)
3. **Days 3-20**: Follow phase breakdown in tasks.md
4. **Daily**: Update task status, flag blockers, commit progress
5. **Weekly**: Demo to stakeholders at phase boundaries

### For Stakeholders
1. Review requirements.md for feature list and success criteria
2. Review design.md for technical decisions
3. Schedule check-ins at phase 4 (day 9) and phase 7 (day 20)
4. Provide feedback on UI mockups during phase 5 (days 11-15)

---

## Questions or Clarifications?

Refer back to the specific spec document:
- **"Why is this needed?"** → Check requirements.md user stories
- **"How is this built?"** → Check design.md architecture sections
- **"What's the next step?"** → Check tasks.md for phase breakdown

---

**Status**: 🟢 **Ready to Code**  
**Branch**: `app-rahul`  
**Next Action**: Start Task B1 (Database Schema & Migrations)

