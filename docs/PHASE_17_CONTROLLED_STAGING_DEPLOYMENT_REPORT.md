# Phase 17: Controlled Staging Deployment Report

**Repository:** `Vertex-Docs-Mobile-App-Development`  
**Branch:** `integration/ai-admin` (tracking `origin/integration/ai-admin` at `cea0883`)  
**Main Branch Parity:** `0 0` (`main` untouched at `45ecc33`)  
**Date:** December 31, 2026  

---

## 1. Executive Summary

All local code, Render Blueprint (`render.yaml`), Dockerfile, Prisma schema/migrations, smoke-check scripts, and automated builds/tests across `backend/`, `ai-service/`, and `web-admin/` are verified and passing. **Live staging deployment and live smoke/functional verification (Steps 7–8) are `BLOCKED`** solely because Render Dashboard access, staging Supabase/Gemini/Razorpay credentials, and approval to commit/push the post-`cea0883` staging config updates (`render.yaml`, `ai-service/Dockerfile`, `scripts/staging-smoke-check.mjs`) are external to this workspace.

---

## 2. Git Branch, Commit & Changed Files

- **Active Branch:** `integration/ai-admin` (`cea0883 fix: resolve Supabase pooler connectivity on Render`)
- **`main` Status:** Untouched (`0 0` vs `origin/main` at `45ecc33`)
- **`git diff --check`:** `EXIT=0` (clean)
- **Modified (Uncommitted):**
  - `render.yaml` (free-tier 3-service staging Blueprint)
  - `ai-service/Dockerfile` (`${PORT:-8000}` + `tesseract-ocr`, `eng`, `tam`)
  - `ai-service/tests/test_ocr.py` (added JPEG OCR test)
  - *(Plus local tool side-effects excluded from staging commits: `mobile/pubspec.lock`, `mobile/windows/flutter/generated_plugin_registrant.*`, `web-admin/tsconfig.tsbuildinfo`)*
- **Untracked (Uncommitted):**
  - `scripts/staging-smoke-check.mjs`
  - `docs/RENDER_FREE_STAGING_DEPLOYMENT_REPORT.md`, `docs/RENDER_STAGING_BRANCH_AND_BLUEPRINT_INVESTIGATION.md`, `docs/PHASE_13_BACKEND_INTEGRATION_DEPLOYMENT_REPORT.md`, `docs/PHASE_14_AI_SERVICE_INTEGRATION_REPORT.md`, `docs/PHASE_15_WEB_ADMIN_INTEGRATION_REPORT.md`, `docs/PHASE_16_COMPLETE_STAGING_INTEGRATION_REPORT.md`, `docs/PHASE_17_CONTROLLED_STAGING_DEPLOYMENT_REPORT.md`

---

## 3. Render Configuration & Supabase Status

- **Render Blueprint (`render.yaml`):**
  1. `vertex-docs-ai-service-staging` (`docker`, `plan: free`, `rootDir: ai-service`, `branch: integration/ai-admin`, `/health`)
  2. `vertex-docs-backend-staging` (`node`, `plan: free`, `rootDir: backend`, `branch: integration/ai-admin`, `node dist/server.js`, `/api/health`)
  3. `vertex-docs-web-admin-staging` (`static`, `rootDir: web-admin`, `branch: integration/ai-admin`, `publishPath: dist`, SPA rewrite `/*` → `/index.html`)
- **Supabase Configuration:**
  - `DATABASE_URL` → Transaction Pooler (`:6543`, `?pgbouncer=true&sslmode=require`)
  - `DIRECT_URL` → Session Pooler (`:5432`, `?sslmode=require`)
  - **Migrations:** 24 `main` migrations + 1 additive `20261221120000_add_download_tickets` migration (not executed against any live DB).

---

## 4. Environment-Variable Checklist (Staging-Only, Never Reuse Production)

- **Backend:** `DATABASE_URL`, `DIRECT_URL`, `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY`, `JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET`, `INTERNAL_SERVICE_SECRET`, `AI_SERVICE_URL`, `CORS_ORIGIN`, `GEMINI_API_KEY`, `RAZORPAY_KEY_ID` (`rzp_test_*`), `RAZORPAY_KEY_SECRET`, `RAZORPAY_WEBHOOK_SECRET`, `GOOGLE_WEB_CLIENT_ID`
- **AI Service:** `GEMINI_API_KEY`, `INTERNAL_SERVICE_SECRET`, `CORS_ORIGIN`, `ENVIRONMENT=production`, `AI_PROVIDER=gemini`, `EMBEDDING_PROVIDER=local`, `GEMINI_MODEL=gemini-3.5-flash-lite`, `TESSERACT_CMD=tesseract`
- **Web Admin:** `VITE_API_BASE_URL`

---

## 5. Automated Testing Results (Step 6 — Local Verified)

- **Backend (`backend/`):** `tsc --noEmit` (`0`), `npm run build` (`0`), `phase6-e2e-workflows.test.ts` (**6/6**), `phase4-ai-ocr-integration.test.ts` (**5/5**), `supabase-pooler-config.test.ts` (**5/5**) — all **PASS**.
- **AI Service (`ai-service/`):** `python -m compileall -q app tests` (`0`), `pytest` across 8 modules (**34/34**) — **PASS** (mocked Gemini & `ocr_runner`).
- **Web Admin (`web-admin/`):** `tsc -b` (`0`), `vite build` (`0`), `vitest run` (**13/13**) — **PASS**.

---

## 6. Deployment, Smoke-Test & Functional Verification (Steps 7–8)

- **Deployed Services:** None deployed from this workspace (`BLOCKED` — requires Render Dashboard Blueprint creation & env vars).
- **`node scripts/staging-smoke-check.mjs`:** **BLOCKED** (requires live Render staging URLs).
- **Live Functional Checks (Supabase migrations, Tesseract binary OCR, Gemini live RAG, Razorpay test mode, Web Admin live browser):** **BLOCKED** pending live staging deployment.

---

## 7. Security Verification

- `buildCorsOptions()` & `build_cors_config()` reject `*` in `NODE_ENV=production`.
- Bearer-only JWTs (`?token=` rejected on all routes), SHA-256 `DownloadTicket`s, `X-Internal-Secret` AI auth, RBAC on `/api/admin/*`, and secret redaction (`[REDACTED_KEY]`) verified.

---

## 8. Remaining Blockers & Exact Next Action Required

1. **Approve Commit & Push:** Approve committing & pushing `render.yaml`, `ai-service/Dockerfile`, `ai-service/tests/test_ocr.py`, `scripts/staging-smoke-check.mjs`, and `docs/*` to `origin/integration/ai-admin`.
2. **Create Render Staging Blueprint:** In Render Dashboard → **New + → Blueprint** → select `integration/ai-admin` and configure staging-only Supabase (`:6543`/`:5432`), Gemini, `JWT_*`, `INTERNAL_SERVICE_SECRET`, `CORS_ORIGIN`, `VITE_API_BASE_URL`, and `rzp_test_*`.
3. **Deploy & Run Smoke Checks:** Deploy `vertex-docs-ai-service-staging` → `vertex-docs-backend-staging` → `vertex-docs-web-admin-staging`, then run `node scripts/staging-smoke-check.mjs`.

---

## Final Verdict: `BLOCKED` (for Live Deployment Execution) / `READY WITH CONDITIONS` (for Code & Blueprint)
