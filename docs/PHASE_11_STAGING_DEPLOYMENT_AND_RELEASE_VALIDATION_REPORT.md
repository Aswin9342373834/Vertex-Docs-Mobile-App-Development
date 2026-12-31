# Phase 11: Vertex Docs Staging Deployment & Release Validation Report

**Branch:** `integration/ai-admin`  
**Date:** December 31, 2026  
**Deployment Status:** **BLOCKED — AWAITING STAGING CREDENTIALS & HOST ACCESS** (No services were falsely claimed deployed; no production systems were touched.)

---

## 1. Staging Architecture

```
  [Flutter Staging App]                     [React Web Admin (Static Hosting)]
   - API_BASE_URL (staging HTTPS)            - VITE_API_BASE_URL (staging HTTPS)
           |                                          |
           +--------------------+---------------------+
                                v
               [Node.js Backend Staging (:10000)]
                - Render / Container Host
                - Strict CORS_ORIGIN (no '*')
                - Bearer Auth + DownloadTickets + RBAC
                                |
               +----------------+----------------+
               v                                 v
  [Staging PostgreSQL]               [Python AI Service Staging (:8000)]
   - Dedicated staging DB             - Docker (python:3.12-bookworm + tesseract-ocr)
   - npx prisma migrate deploy        - X-Internal-Secret + Gemini RAG + Real OCR
```

---

## 2. Staging Configurations Prepared (Placeholders Only)

1. `ai-service/Dockerfile` — Added `tesseract-ocr`, `tesseract-ocr-eng`, and `tesseract-ocr-tam` to the Docker image so scanned PDF/image OCR works in staging/production containers.
2. `render.yaml` — Updated `CORS_ORIGIN` from `"*"` to `sync: false` (since `buildCorsOptions()` rejects `"*"` when `NODE_ENV=production`) and updated `GEMINI_MODEL` to `gemini-3.5-flash-lite`.
3. Created placeholder templates (zero secrets):
   - `backend/.env.staging.example`
   - `ai-service/.env.staging.example`
   - `web-admin/.env.staging.example`
   - `mobile/.env.staging.example`

---

## 3. Blocked Actions Requiring Your Credentials / Approval

Per Phase 11 safety rules, execution stopped before live deployment because the following external credentials/environments are unavailable in this workspace:

1. **Staging PostgreSQL Database (`DATABASE_URL` & `DIRECT_URL`):** Required to run `npx prisma migrate deploy` and execute DB-backed integration tests (`test:auth`, `totp-mfa`, `email-otp-register`, `test:rate-limit`, `test:subscription`, `test:payment`, `test:admin`, `phase5c1-wopi-multi-format`).
2. **Hosting Provider & Secret Values:** Render/cloud account access plus staging `GEMINI_API_KEY`, `JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET`, `INTERNAL_SERVICE_SECRET`, Razorpay `rzp_test_*` keys, `GOOGLE_WEB_CLIENT_ID`, and explicit `CORS_ORIGIN` URLs.
3. **Android Release Signing (`mobile/android/key.properties` + `.jks` keystore):** Required before `flutter build apk --release` or `flutter build appbundle --release` can succeed.
4. **macOS + Xcode Environment:** Required to build and validate the iOS staging archive.

---

## 4. Rollback & Recovery Procedures

- **Deployment Rollback:** Revert to the previous Render/container deployment revision; set `autoDeploy: false` in `render.yaml`.
- **Environment Rollback:** Restore prior `CORS_ORIGIN`, `AI_PROVIDER`, and `GEMINI_MODEL` env vars in the staging dashboard and restart the service.
- **Database Backup & Recovery:** Take a `pg_dump` snapshot before running `npx prisma migrate deploy`; note `20261221120000_add_download_tickets` is purely additive (`CREATE TABLE IF NOT EXISTS "download_tickets"`), so rollback only requires `DROP TABLE IF EXISTS "download_tickets";` if needed.

---

## 5. Next Step

Provide or configure the staging PostgreSQL URL, staging hosting/Gemini/Razorpay test credentials, and `mobile/android/key.properties` (or confirm whether to proceed to Phase 12 / commit & PR preparation) before live staging deployment validation can run.
