```skill
---
name: design-docs
description:
  Guide to finding design documentation in the SpineSense project. Use when
  you need to understand requirements, database schema, backend architecture,
  environment setup, or frontend screen designs. Start here before exploring
  code to understand the intent behind any feature.
---

# Design Documentation Map

All design docs live under `docs/`. Each subdirectory covers a distinct
concern. Start with the README in each directory for an index.

## Directory Overview

| Directory | Purpose | Start here |
|-----------|---------|------------|
| `docs/requirements/` | Functional & non-functional requirements for both apps | `README.md` |
| `docs/schemas/` | Database table designs (not SQL — specifications for migrations) | `README.md` |
| `docs/backend/` | Backend implementation plans (DB layer, API layer) | Read both files |
| `docs/environment/` | Local vs cloud setup, Docker Compose, protocols, scaling | `README.md` |
| `docs/patient_app/` | Screen-by-screen mobile app frontend designs | `README.md` |
| `docs/provider_platform/` | Page-by-page web provider platform frontend designs | `README.md` |

## When to Read What

| You want to know... | Read |
|----------------------|------|
| What the product does and what features exist | `docs/requirements/` |
| What tables exist and how they relate | `docs/schemas/` (8 domain files) |
| How the Python API is structured (routes, services, models) | `docs/backend/api-layer-plan.md` |
| How the DB layer works (SQLAlchemy, migrations, RLS) | `docs/backend/database-layer-plan.md` |
| How to run locally with Docker Compose | `docs/environment/01-docker-compose.md` |
| What Protocol abstractions exist for cloud services | `docs/environment/02-protocols.md` |
| How adapters, LiteLLM, and config work | `docs/environment/03-adapters-and-config.md` |
| What can't be done locally and how we mitigate | `docs/environment/04-local-limitations.md` |
| How to migrate from local to Azure cloud | `docs/environment/05-environments-and-migration.md` |
| DB scaling (pooling, replicas, cache, audit writes) | `docs/environment/06-database-scaling.md` |
| Test strategy and fixtures across environments | `docs/environment/07-testing.md` |
| How a specific patient app screen should work | `docs/patient_app/` (13 screen files) |
| How a specific provider platform page should work | `docs/provider_platform/` (12 page files) |

## Key Files by Domain

### Requirements (2 files)
- `patient_app_requirements.md` — ~65 requirements, prefix `PA-`
- `provider_platform_requirements.md` — ~85 requirements, prefix `PP-`

### Database Schemas (8 files)
- `01_identity_auth.md` — users, credentials, login_attempts, sessions
- `02_practice_organization.md` — practices, staff_members, invitations
- `03_patient_health_data.md` — patients, conditions, medications, surgeries
- `04_symptom_recording.md` — symptom_entries, daily_checkins, body_diagrams
- `05_provider_linking_consent.md` — patient_practice_links, consents
- `06_clinical_documentation.md` — encounters, notes, care_plans, templates
- `07_audit_compliance.md` — audit_log, disclosure_accounting, data_export_log
- `08_blob_storage.md` — document_uploads, blob key structure, containers

### Backend Plans (2 files)
- `database-layer-plan.md` — SQLAlchemy models, Alembic migrations, RLS, indexing
- `api-layer-plan.md` — FastAPI routes, service layer, JWT auth, pagination

### Environment Architecture (7 files + README)
- See `docs/environment/README.md` for the full index

### Patient App Screens (13 files)
- Numbered `01` through `13`, one per screen (login → settings)
- Tech: React Native, Expo, TypeScript, Expo Router

### Provider Platform Pages (12 files)
- Numbered `01` through `12`, one per page (login → audit log)
- Tech: Next.js App Router, React 19, TypeScript, TailwindCSS

## Tips

- Every directory has a `README.md` — read it first for context and an index.
- Schema docs describe tables; `docs/backend/database-layer-plan.md` describes
  how to implement them in SQLAlchemy + Alembic.
- Requirement IDs (like `PA-AUTH-001` or `PP-AI-003`) are referenced throughout
  all docs. Search for an ID to trace a requirement from spec → schema → plan.
- Frontend design docs reference backend API endpoints they depend on.
```
