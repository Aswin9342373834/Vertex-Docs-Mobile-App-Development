# Render Supabase `P1001` Connection Fix Report

**Branch:** `integration/ai-admin`  
**Observed Render Error:** `Prisma P1001: Can't reach database server at db.kwjyxzghppggrpbcbfnx.supabase.co:5432`  
**Date:** December 31, 2026  

---

## 1. Root Cause of `P1001` on Render

1. **Supabase Direct Endpoint Is IPv6-Only; Render Is IPv4-Only:**
   - `db.<project-ref>.supabase.co:5432` resolves only to IPv6. Render's standard Node.js runtime only has IPv4 outbound routing, so any connection to `db.<project-ref>.supabase.co:5432` fails with `P1001`.
2. **Render Dashboard `DIRECT_URL` / `DATABASE_URL` Override:**
   - In `render.yaml`, `DATABASE_URL` and `DIRECT_URL` are marked `sync: false`, meaning Render Dashboard environment variables override `render.yaml` and supply the actual values.
   - `prisma migrate deploy` reads `datasource.db.directUrl = env("DIRECT_URL")` from `backend/prisma/schema.prisma`. When `DIRECT_URL` in Render Dashboard is set to `db.<project-ref>.supabase.co:5432`, `prisma migrate deploy` attempts to reach the IPv6-only host.
3. **Unpushed Local `integration/ai-admin` Changes:**
   - Previous fixes on `integration/ai-admin` were not yet committed/pushed to GitHub, so Render was still building the older `origin` commit.
4. **Missing IPv6 Direct-Host Fallback & Diagnostics:**
   - `buildMigrationDatasourceUrl()` previously only rewrote `*.pooler.supabase.com:6543` → `:5432`, and did not fall back when `DIRECT_URL` was `db.<ref>.supabase.co` while `DATABASE_URL` was already `*.pooler.supabase.com`.

---

## 2. Code & Diagnostic Improvements Made

1. **`backend/src/lib/prisma.ts`:**
   - Added `isSupabaseDirectIpv6Host()` (`/^db\.[^.]+\.supabase\.co$/i`).
   - Added `describeDatabaseTarget()` returning only `{ host, port, connectionType }` (never passwords, usernames, query parameters, or full URLs).
   - Updated `buildMigrationDatasourceUrl(directUrl, databaseUrl)` so if `DIRECT_URL` points to IPv6-only `db.<ref>.supabase.co` and `DATABASE_URL` points to IPv4 `*.pooler.supabase.com`, it automatically uses the IPv4 pooler on **Session Pooler port `5432`** (stripping `pgbouncer=true` and enforcing `sslmode=require`).
2. **`backend/src/startup.ts`:**
   - Logs `[Vertex Docs Backend] Migration target: host=..., port=..., type=...` before `prisma migrate deploy`.
   - Emits a clear warning if `DIRECT_URL` still resolves to `supabase-direct-ipv6`.
3. **`backend/src/server.ts`:**
   - Logs `[Vertex Docs Backend] Runtime database target: host=..., port=..., type=...` at startup before `connectWithRetry()`, and warns if `DATABASE_URL` resolves to `supabase-direct-ipv6`.
4. **`backend/src/tests/supabase-pooler-config.test.ts`:**
   - Expanded to 5 assertions covering Transaction Pooler (`:6543`), Session Pooler (`:5432`), `:6543` → `:5432` conversion, IPv6 `db.*.supabase.co` `DIRECT_URL` fallback to IPv4 pooler `DATABASE_URL`, and `describeDatabaseTarget()` secret-free diagnostics.

---

## 3. Exact Render Environment Variables Required

In the Render Dashboard for `vertex-docs-backend-staging` (using your **Supabase Connect → Pooler** strings, **not** the Direct `db.<ref>.supabase.co` string):

1. **`DATABASE_URL`** (Supabase **Transaction Pooler**, port **`6543`**):
   `postgresql://postgres.<PROJECT_REF>:<URL_ENCODED_PASSWORD>@aws-0-<REGION>.pooler.supabase.com:6543/postgres?pgbouncer=true&sslmode=require&connection_limit=5&pool_timeout=20`
2. **`DIRECT_URL`** (Supabase **Session Pooler**, port **`5432`**):
   `postgresql://postgres.<PROJECT_REF>:<URL_ENCODED_PASSWORD>@aws-0-<REGION>.pooler.supabase.com:5432/postgres?sslmode=require&connection_limit=1`

> **Important:** Note the username format `postgres.<PROJECT_REF>` (not plain `postgres`) and URL-encode any special characters in the password (e.g., `@` → `%40`, `#` → `%23`).

---

## 4. Verification Results

- `npx prisma validate`: **PASS** (`0`)
- `npx prisma generate` (`v6.4.1`): **PASS** (`0`)
- `npx tsc --noEmit` & `npm run build`: **PASS** (`0`)
- `supabase-pooler-config.test.ts`: **PASS (5/5)**
- **Live Render / Supabase Connection:** **Pending** committing/pushing `integration/ai-admin` (after your approval) and updating `DATABASE_URL` / `DIRECT_URL` in the Render Dashboard.
