# Render Separate Staging Deployment Checklist & Report

**Repository:** `Vertex-Docs-Mobile-App-Development`  
**Branch:** `integration/ai-admin`  
**Blueprint:** `render.yaml`  
**Date:** December 31, 2026  

---

## 1. Inspection of Existing `render.yaml` & Duplication Assessment

- **Original `render.yaml`:** Contained only `vertex-docs-backend-staging` (Node.js runtime). `ai-service` and `web-admin` were not yet defined in `render.yaml`.
- **Can the existing Render production service be duplicated safely?**
  - **Yes — ONLY as a new Blueprint/service with a separate name (`*-staging`), separate `branch: integration/ai-admin`, separate staging Supabase database, and freshly generated secrets.**
  - **Never** reuse production `DATABASE_URL`, `DIRECT_URL`, `JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET`, `INTERNAL_SERVICE_SECRET`, or live `rzp_live_*` Razorpay keys.

---

## 2. Prepared Staging Services in `render.yaml` (`autoDeploy: false`)

| Service Name | Type / Runtime | `rootDir` | Build / Docker | Start / Publish | Health Check |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `vertex-docs-backend-staging` | `web` (`node`) | `backend` | `npm ci && npx prisma generate && npm run build` | `node dist/server.js` | `/api/health` |
| `vertex-docs-ai-service-staging` | `web` (`docker`) | `ai-service` | `./Dockerfile` (includes `tesseract-ocr`, `eng`, `tam`) | Uvicorn `:8000` | `/health` |
| `vertex-docs-web-admin-staging` | `web` (`static`) | `web-admin` | `npm ci && npm run build` | `dist` | `/` |

---

## 3. Required Staging Environment Variable Names (No Secrets Stored)

### A. `vertex-docs-backend-staging`
- **Database (Separate Staging Supabase Project):**
  - `DATABASE_URL` — Supabase **Transaction Pooler (`:6543`)** with `postgres.<STAGING_REF>`, URL-encoded password, `?pgbouncer=true&sslmode=require&connection_limit=5&pool_timeout=20`
  - `DIRECT_URL` — Supabase **Session Pooler (`:5432`)** with `postgres.<STAGING_REF>`, URL-encoded password, `?sslmode=require&connection_limit=1`
  - `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `SUPABASE_SECRET_KEY` (from staging Supabase project)
- **Security & Auth (Freshly Generated for Staging):**
  - `JWT_ACCESS_SECRET`, `JWT_REFRESH_SECRET`, `INTERNAL_SERVICE_SECRET` (64-char random hex)
  - `CORS_ORIGIN` = exact `https://<vertex-docs-web-admin-staging>.onrender.com` (never `*`)
  - `GOOGLE_WEB_CLIENT_ID` (optional staging OAuth client)
- **AI & Payments:**
  - `AI_SERVICE_URL` = `https://<vertex-docs-ai-service-staging>.onrender.com`
  - `GEMINI_API_KEY` (staging key), `AI_PROVIDER=gemini`, `GEMINI_MODEL=gemini-3.5-flash-lite`
  - `RAZORPAY_KEY_ID` (`rzp_test_*`), `RAZORPAY_KEY_SECRET` (test), `RAZORPAY_WEBHOOK_SECRET` (test)

### B. `vertex-docs-ai-service-staging`
- `HOST=0.0.0.0`, `PORT=8000`, `ENVIRONMENT=production`, `TESSERACT_CMD=tesseract`
- `AI_PROVIDER=gemini`, `EMBEDDING_PROVIDER=local`, `GEMINI_MODEL=gemini-3.5-flash-lite`
- `INTERNAL_SERVICE_SECRET` (exact match with `vertex-docs-backend-staging`)
- `CORS_ORIGIN` = `https://<vertex-docs-backend-staging>.onrender.com`
- `GEMINI_API_KEY` (staging key)

### C. `vertex-docs-web-admin-staging`
- `VITE_API_BASE_URL` = `https://<vertex-docs-backend-staging>.onrender.com/api`

---

## 4. Step-by-Step Staging Deployment Checklist

1. **Create Separate Staging Supabase Project** and copy its Transaction Pooler (`:6543`) and Session Pooler (`:5432`) URLs.
2. **Approve & Push `integration/ai-admin`** (do not touch `main`).
3. **Create Staging Blueprint on Render** from `Vertex-Docs-Mobile-App-Development` (`branch: integration/ai-admin`, `render.yaml`).
4. **Deploy `vertex-docs-ai-service-staging` first** with `INTERNAL_SERVICE_SECRET`, `GEMINI_API_KEY`, and placeholder `CORS_ORIGIN`; verify `GET /health` returns `200`.
5. **Deploy `vertex-docs-backend-staging` second** with staging `DATABASE_URL` (`:6543`), `DIRECT_URL` (`:5432`), `AI_SERVICE_URL`, `INTERNAL_SERVICE_SECRET`, `JWT_*`, `CORS_ORIGIN`, and `rzp_test_*`; verify startup logs show `prisma migrate deploy` applied cleanly (no `P1001`) and `GET /api/health` returns `200`.
6. **Deploy `vertex-docs-web-admin-staging` third** with `VITE_API_BASE_URL`; update `CORS_ORIGIN` on `vertex-docs-backend-staging` and `vertex-docs-ai-service-staging` to the exact Render URLs.
7. **Smoke Test:** Admin login, `/admin/ai` (Python AI + OCR + Gemini + RAG `ONLINE`/`AVAILABLE`), document upload + OCR + Gemini RAG chat + single-use download ticket.
