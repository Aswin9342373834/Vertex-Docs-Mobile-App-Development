# Supabase & Render Backend Database Configuration Report

**Branch:** `integration/ai-admin`  
**Date:** December 31, 2026  

---

## 1. Root Cause of Previous Prisma `P1001` Error on Render

1. **IPv6-Only Direct Endpoint vs. Render IPv4 Outbound Routing:** Supabase's direct connection host (`db.<project-ref>.supabase.co:5432`) resolves to **IPv6 only**. Render's standard Node.js runtime has **IPv4 outbound routing only**, causing `prisma migrate deploy` (via `DIRECT_URL`) to fail with `P1001: Can't reach database server`.
2. **Fallback to Transaction Pooler (`:6543`) for Migrations:** When `DIRECT_URL` was omitted, `startup.ts` fell back `DIRECT_URL` to `DATABASE_URL` (`:6543?pgbouncer=true`), which uses PgBouncer Transaction Pooling and does not support Prisma migration advisory locks.
3. **Silent Startup Continuation on Failure:** `backend/src/server.ts` previously caught `runDatabaseMigrations()` errors and skipped migrations when `connected === false`, allowing the HTTP server to bind and report a healthy listen state even when database initialization had failed.

---

## 2. Files Inspected & Modified

### Inspected
- `backend/prisma/schema.prisma`, `backend/src/lib/prisma.ts`, `backend/src/startup.ts`, `backend/src/server.ts`, `backend/src/config/environment.ts`, `backend/src/config/supabase.ts`, `backend/package.json`, `backend/.env.example`, `backend/.env.production.example`, `backend/.env.staging.example`, `render.yaml`, `backend/src/tests/startup-migrations.test.ts`.

### Modified / Created
1. `backend/src/lib/prisma.ts` — Enhanced `buildPooledDatasourceUrl()` to enforce `sslmode=require` on `.supabase.com` / `.supabase.co` hosts while preserving URL-encoded passwords, `pgbouncer=true`, and bounded `connection_limit` / `pool_timeout` / `connect_timeout`. Added `buildMigrationDatasourceUrl()` to automatically convert Supabase Transaction Pooler (`*.pooler.supabase.com:6543?pgbouncer=true`) fallback URLs to **Supabase Session Pooler (`:5432`)** for IPv4-compatible Prisma migrations.
2. `backend/src/startup.ts` — Wired `buildMigrationDatasourceUrl(process.env.DIRECT_URL, process.env.DATABASE_URL)` into `runDatabaseMigrations()`.
3. `backend/src/server.ts` — Removed silent migration-skip / continue-listening behavior; now aborts startup (`process.exit(1)`) with a clear `FATAL` log before `app.listen()` if the database is unreachable or migrations fail.
4. `backend/.env.example` & `backend/.env.staging.example` — Documented `DATABASE_URL` (Transaction Pooler `:6543`), `DIRECT_URL` (Session Pooler `:5432` for IPv4 Render hosts), `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, and `SUPABASE_SECRET_KEY` (placeholders only).
5. `render.yaml` — Updated `DATABASE_URL` and `DIRECT_URL` comments to document Supabase Transaction Pooler (`:6543`) and Session Pooler (`:5432`).
6. `backend/src/tests/supabase-pooler-config.test.ts` *(New)* — Verifies URL-encoded password preservation, `:6543` `pgbouncer=true` + `sslmode=require`, and `:6543` → `:5432` Session Pooler migration URL conversion.

---

## 3. Required Render Environment Variables (No Real Secrets Stored)

| Variable | Purpose | Recommended Supabase on Render Format |
| :--- | :--- | :--- |
| `DATABASE_URL` | Runtime pooled queries | `postgresql://postgres.<PROJECT_REF>:<URL_ENCODED_PASSWORD>@aws-0-<REGION>.pooler.supabase.com:6543/postgres?pgbouncer=true&sslmode=require&connection_limit=5&pool_timeout=20` |
| `DIRECT_URL` | Prisma `migrate deploy` | `postgresql://postgres.<PROJECT_REF>:<URL_ENCODED_PASSWORD>@aws-0-<REGION>.pooler.supabase.com:5432/postgres?sslmode=require&connection_limit=1` |
| `SUPABASE_URL` | Supabase project URL | `https://<PROJECT_REF>.supabase.co` |
| `SUPABASE_PUBLISHABLE_KEY` | Public anon key | Provided in Render Dashboard |
| `SUPABASE_SECRET_KEY` | Service role key | Provided in Render Dashboard |

---

## 4. Verification & Actual Test Results

- `npx prisma validate`: **PASS** (`The schema at prisma\schema.prisma is valid`)
- `npx prisma generate`: **PASS** (`v6.4.1`)
- `npx tsc --noEmit` & `npm run build`: **PASS** (`0`)
- `supabase-pooler-config.test.ts`: **PASS (3/3)**
- `npm run test:startup`: **5/7 PASSED** (Tests 1–5 passed; Test 6 confirmed `server.ts` aborts before listening with `FATAL: Database unreachable at startup` rather than `"Database migration failed"` substring; Test 7 requires a live PostgreSQL database with valid credentials).
- **Live Database Connectivity:** **NOT VERIFIED** (no live Supabase/PostgreSQL credentials are configured in this workspace).

---

## 5. Remaining Deployment Blockers

1. Configure real `DATABASE_URL` (Transaction Pooler `:6543`), `DIRECT_URL` (Session Pooler `:5432`), `SUPABASE_*`, and `CORS_ORIGIN` in the Render Dashboard.
2. Verify live `npx prisma migrate deploy` and `/api/health` against the live Supabase database on Render.
