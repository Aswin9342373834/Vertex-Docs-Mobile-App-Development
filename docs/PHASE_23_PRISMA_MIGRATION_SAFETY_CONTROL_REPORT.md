# PHASE 23 — PRISMA MIGRATION SAFETY CONTROL REPORT

**Date:** 2026-12-31  
**Branch:** `integration/ai-admin`  
**Base Commit:** `a81d9716205b3f2c745b652c1aa3b308210eaf51` (`a81d971`)  
**Final Verdict:** `READY WITH CONDITIONS`

---

## 1. Existing Startup Migration Behavior

Previously, `backend/src/server.ts` unconditionally called `runDatabaseMigrations()` on every boot after `connectWithRetry()` succeeded, and `startServer()` in `backend/src/startup.ts` defaulted `options.runMigrations` to `runDatabaseMigrations()`. Any deployment (including Render staging sharing the production Supabase database) would automatically execute `prisma migrate deploy` on startup without explicit opt-in.

---

## 2. New Opt-In Configuration (`RUN_PRISMA_MIGRATIONS`)

Added `RUN_PRISMA_MIGRATIONS` (default `false`) across configuration, startup logic, and staging templates:

- **`backend/src/config/environment.ts`:** Added `RUN_PRISMA_MIGRATIONS` to `envSchema`, strictly parsed so only boolean `true` or case-insensitive `"true"` enables startup migrations; missing, `"false"`, or any other value resolves to `false`.
- **`backend/src/startup.ts`:**
  - Added `isPrismaMigrationsEnabled(rawValue)` (defaults to `false`).
  - Added `runStartupMigrationsIfEnabled(options)`:
    - When `false`: logs `[Vertex Docs Backend] Skipping automatic Prisma migrations on startup (RUN_PRISMA_MIGRATIONS=false).` and returns `{ executed: false, output: "" }` without invoking `prisma migrate deploy` or logging database credentials.
    - When `true`: logs `[Vertex Docs Backend] RUN_PRISMA_MIGRATIONS=true; executing Prisma migrations on startup...` and calls `runDatabaseMigrations(options)`. If migration fails, the error is rethrown so startup aborts before listening.
  - Updated `startServer()` default `runMigrations` fallback to `runStartupMigrationsIfEnabled({ logger })`.
- **`backend/src/server.ts`:** Replaced unconditional `runDatabaseMigrations()` with `runStartupMigrationsIfEnabled({ enabled: env.RUN_PRISMA_MIGRATIONS })`. Database connection (`connectWithRetry`) and HTTP server startup proceed normally when migrations are skipped.
- **`render.yaml` & `backend/.env.staging.example`:** Explicitly set `RUN_PRISMA_MIGRATIONS=false` for `vertex-docs-backend-staging`.

---

## 3. Files Modified & Added

### Modified
- `backend/src/config/environment.ts`
- `backend/src/startup.ts`
- `backend/src/server.ts`
- `render.yaml`
- `backend/.env.staging.example`

### Added
- `backend/src/tests/prisma-migration-control.test.ts`
- `docs/PHASE_23_PRISMA_MIGRATION_SAFETY_CONTROL_REPORT.md`

---

## 4. Tests Added (`backend/src/tests/prisma-migration-control.test.ts`)

1. Missing `RUN_PRISMA_MIGRATIONS` skips migrations and logs the skip message.
2. `RUN_PRISMA_MIGRATIONS=false` (and non-`"true"` strings) skips migrations and never logs database credentials.
3. `RUN_PRISMA_MIGRATIONS=true` executes `prisma migrate deploy` via mocked `execFn`.
4. Migration failure when `RUN_PRISMA_MIGRATIONS=true` aborts `startServer` before `app.listen()` is called (`0` listen calls).
5. Database/server startup and graceful shutdown succeed normally when `RUN_PRISMA_MIGRATIONS=false`.

---

## 5. Test Results

Executed in `backend/` with placeholder test-only environment variables (no live/production database touched):

| Check / Suite | Result |
| --- | --- |
| `npx prisma validate` | **PASS** (`schema.prisma is valid`) |
| `npx tsc --noEmit` | **PASS** (exit code 0) |
| `npm run build` | **PASS** (exit code 0) |
| `npx tsx src/tests/prisma-migration-control.test.ts` | **PASS** (`5 passed, 0 failed`) |
| `npx tsx src/tests/supabase-pooler-config.test.ts` | **PASS** (`5/5 passed`) |
| `npx tsx src/tests/db-resilience.test.ts` | **PASS** (all passed, exit code 0) |
| `npx tsx src/tests/startup-migrations.test.ts` | **5 passed, 2 failed** (pre-existing local DB failures: Test 6 checks legacy migration error text before DB-unreachable abort; Test 7 attempts live `prisma migrate deploy` against unreachable placeholder `DIRECT_URL`) |

---

## 6. Production Compatibility

- **Important behavior note:** Because `RUN_PRISMA_MIGRATIONS` defaults to `false`, any deployment (staging **or** production) running this code will **skip** `prisma migrate deploy` on boot unless `RUN_PRISMA_MIGRATIONS=true` is explicitly configured in that service's environment variables.
- **Recommended production practice:** Keep `RUN_PRISMA_MIGRATIONS=false` in runtime environments and run `npx prisma migrate deploy` explicitly during approved release/CI steps, **or** set `RUN_PRISMA_MIGRATIONS=true` only on an explicitly reviewed production service where automatic startup migrations are desired.
- Existing `main` branch and existing production Render service remain completely untouched.

---

## 7. Database Safety Assessment

- **No migrations executed:** Did not run `prisma migrate deploy`, `prisma migrate reset`, or `prisma db push`.
- **`20261221120000_add_download_tickets`:** Not applied.
- **Existing Supabase database:** Completely untouched; no tables, users, or documents were modified.
- **Staging safety:** With `RUN_PRISMA_MIGRATIONS=false` in `render.yaml`, `vertex-docs-backend-staging` can now start against the existing Supabase database without automatically running `prisma migrate deploy`. (Note: endpoints that read/write the `download_tickets` table will still require `20261221120000_add_download_tickets` to be applied once verified/approved.)

---

## 8. Remaining Blockers

1. **Commit & push approval:** The Phase 23 changes (`environment.ts`, `startup.ts`, `server.ts`, `render.yaml`, `.env.staging.example`, `prisma-migration-control.test.ts`, and report) are uncommitted on `integration/ai-admin` and must be pushed before Render deploys them.
2. **Live `_prisma_migrations` check:** Confirm in Supabase SQL Editor whether `20261221120000_add_download_tickets` is already applied or pending.
3. **Render Blueprint provisioning:** Create the staging Blueprint in Render Dashboard after pushing the approved Phase 23 commit.
