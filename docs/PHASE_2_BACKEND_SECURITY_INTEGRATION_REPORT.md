# Phase 2: Vertex Docs Backend & Database Security Integration Report

**Branch:** `integration/ai-admin`  
**Base Commit:** `45ecc33` (`main`)  
**Source Integrated:** `admin-source/main` (`ea7c567`)  
**Date:** December 31, 2026  

---

## 1. Files Added

1. `backend/src/services/download-ticket.service.ts` — Cryptographically secure single-use download ticket issuance (`crypto.randomBytes(32)`), SHA-256 hashed storage (`DownloadTicket` / `download_tickets`), short TTL (60s), atomic `DELETE ... RETURNING` consumption bound to `(ticket_hash, resource_type, resource_id)`, `authenticateDownloadRequest()` helper, and explicit rejection of legacy `?token=` JWT query parameters.
2. `backend/prisma/migrations/20261221120000_add_download_tickets/migration.sql` — Additive PostgreSQL migration creating `download_tickets` table, unique `ticket_hash` index, composite `(user_id, resource_type, resource_id)` index, `expires_at` index, and `ON DELETE CASCADE` foreign key to `users(id)`.
3. `backend/src/tests/download-ticket.test.ts` — Single-use download ticket regression suite.
4. `backend/src/tests/payment-security-unit.test.ts` — Payment signature, webhook HMAC, refund revocation, and production sandbox-bypass regression suite.
5. `backend/src/tests/production-cors-unit.test.ts` — Production CORS fail-closed unit tests.
6. `backend/src/tests/public-registration-unit.test.ts` — `ALLOW_PUBLIC_REGISTRATION` and `registerSchema` mass-assignment protection unit tests (updated for `main`'s `verificationTicket` flow).

---

## 2. Files Modified

1. `backend/prisma/schema.prisma` — Added `DownloadTicket` model and `User.downloadTickets` relation while preserving all `main` models (`EmailVerificationOtp`, `EmailVerificationTicket`, `TotpFactor`, `SecurityAuditEvent`, `SignatureEvent`, `UserNotification`, `DocumentPermission`).
2. `backend/src/app.ts` — Added `buildCorsOptions()` and applied `cors(buildCorsOptions(env.CORS_ORIGIN, env.NODE_ENV))` while preserving `compression` middleware and `longRunningRequestTimeout`.
3. `backend/src/middlewares/subscription.middleware.ts` — Added `evaluateCloudAccess()` and updated `checkCloudAccessForUser()` to select `subscriptionEndDate` alongside `subscriptionExpiresAt`.
4. `backend/src/modules/payments/payment.controller.ts` — Passed `sandboxVerification: validated.sandboxVerification` to `PaymentService.verifyPayment()`.
5. `backend/src/modules/payments/payment.service.ts` — Added production `sandboxVerification === true` rejection (`403 Forbidden`), `evaluateCloudAccess(user).hasCloudAccess` on idempotent `CAPTURED` responses, atomic `updateMany({ where: { orderId, status: { not: "CAPTURED" } } })` failure guards, Razorpay capture verification via `razorpay.payments.fetch(paymentId)`, webhook amount/currency validation, and `payment.refunded` / `refund.processed` plan revocation handler.
6. `backend/src/config/environment.ts` — Added `ALLOW_PUBLIC_REGISTRATION` (default `true`) while preserving `OFFICE_CONVERTER_*` and `GOOGLE_WEB_CLIENT_ID` validation.
7. `backend/src/services/auth.service.ts` — Updated `register()` and `sendRegistrationEmailOtp()` to gate on `ALLOW_PUBLIC_REGISTRATION` / `ALLOW_STAGING_REGISTRATION`, preserving Email OTP, TOTP MFA, JWT, Google Sign-In, and `STAGING_ALLOWED_EMAILS`.
8. `backend/src/controllers/document.controller.ts` — Added `issueDownloadTicket()` and updated `download()` to use `authenticateDownloadRequest(req, "DOCUMENT", id)` and `checkCloudAccessForUser(actor.id, "GET")` with `Cache-Control: no-store` and `X-Content-Type-Options: nosniff`, while preserving `shareToken` and `DocumentPermissionService`.
9. `backend/src/routes/document.routes.ts` — Exposed `GET /:id/download` before `authenticateToken` (handled inside `DocumentController.download` via Bearer or `?ticket=`) and added `POST /:id/download-ticket`, preserving all sharing, permission, merge, upload, and delete routes.
10. `backend/src/routes/wopi.routes.ts` — Moved `GET /sessions/:sessionId/download` before `officeRouter.use(authenticateToken)` using `authenticateDownloadRequest(req, "OFFICE_SESSION", sessionId)` and added `POST /sessions/:sessionId/download-ticket`, preserving all WOPI/Collabora endpoints.
11. `backend/src/middlewares/auth.middleware.ts` — Removed `?token=` JWT query-parameter fallback from `authenticateToken()` so all authenticated API routes require `Authorization: Bearer` headers (caught during final audit by `download-ticket.test.ts`), while preserving `totpFactor.count()`, `aal`, `mfaEnabled`, and `requireAal2()`.

---

## 3. Database Changes

- **Schema:** Added `DownloadTicket` (`download_tickets`) to `backend/prisma/schema.prisma`, validated with `npx prisma validate` (exit code `0`), and generated Prisma Client (`v6.4.1`) locally via `npx prisma generate`.
- **Migration NOT Applied:** Per safety rules, no migration was executed against any database.

### Migration SQL (`backend/prisma/migrations/20261221120000_add_download_tickets/migration.sql`)

```sql
-- CreateTable
CREATE TABLE IF NOT EXISTS "download_tickets" (
    "id" TEXT NOT NULL,
    "ticket_hash" TEXT NOT NULL,
    "user_id" TEXT NOT NULL,
    "resource_type" TEXT NOT NULL,
    "resource_id" TEXT NOT NULL,
    "expires_at" TIMESTAMP(3) NOT NULL,
    "created_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "download_tickets_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE UNIQUE INDEX IF NOT EXISTS "download_tickets_ticket_hash_key" ON "download_tickets"("ticket_hash");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "download_tickets_expires_at_idx" ON "download_tickets"("expires_at");

-- CreateIndex
CREATE INDEX IF NOT EXISTS "download_tickets_user_id_resource_type_resource_id_idx" ON "download_tickets"("user_id", "resource_type", "resource_id");

-- AddForeignKey
ALTER TABLE "download_tickets"
    ADD CONSTRAINT "download_tickets_user_id_fkey"
    FOREIGN KEY ("user_id") REFERENCES "users"("id")
    ON DELETE CASCADE ON UPDATE CASCADE;
```

**Approval Required:** Please confirm before running `npx prisma migrate deploy` against your target database.

---

## 4. API Changes

- `POST /api/documents/:id/download-ticket` — Issues a 60-second single-use ticket (`201 Created`) for `DOCUMENT` resources (supports `shareToken` for shared documents).
- `GET /api/documents/:id/download` — Accepts `Authorization: Bearer <jwt>` or `?ticket=<ticket>`; rejects `?token=<jwt>` query parameters with `401`.
- `POST /api/office/sessions/:sessionId/download-ticket` — Issues a 60-second single-use ticket (`201 Created`) for `OFFICE_SESSION` resources.
- `GET /api/office/sessions/:sessionId/download` — Accepts `Authorization: Bearer <jwt>` or `?ticket=<ticket>`; rejects `?token=<jwt>` query parameters with `401`.

---

## 5. Security Improvements

- **Single-Use Download Tickets:** Eliminates JWT exposure in URL query strings/proxy logs; tickets are 256-bit random tokens stored as SHA-256 hashes, bound to `(userId, resourceType, resourceId)`, and atomically deleted on first use.
- **Fail-Closed Production CORS:** `buildCorsOptions()` throws at startup in `production` if `CORS_ORIGIN` is empty or contains `*`, and never pairs wildcard origins with `credentials: true`.
- **Payment & Webhook Hardening:** Blocks `sandboxVerification: true` in production (`403`), prevents failed verification attempts from overwriting `CAPTURED` payments, verifies Razorpay capture state, validates webhook amount/currency, and revokes access on `payment.refunded` / `refund.processed`.
- **Subscription Evaluation:** `evaluateCloudAccess()` unifies `FREE`, `EXPIRED`, and `CANCELLED` expiry checks across `subscriptionExpiresAt` and `subscriptionEndDate`.

---

## 6. Tests Executed & Actual Results

All commands were executed inside `backend/` after the final edit (with ephemeral process-scoped `NODE_ENV=test`, dummy `DATABASE_URL`, and dummy test secrets, since no `.env` or live PostgreSQL instance is configured in this workspace):

| Check / Test Suite | Command | Result | Details |
| :--- | :--- | :--- | :--- |
| Prisma Validate | `npx prisma validate` | **PASS** | Schema valid (with `DATABASE_URL` & `DIRECT_URL`) |
| Prisma Generate | `npx prisma generate` | **PASS** | Generated Prisma Client `v6.4.1` |
| TypeScript Typecheck | `npx tsc --noEmit` | **PASS** | Exit code `0` |
| Production Build | `npm run build` | **PASS** | Exit code `0` |
| Download Ticket Tests | `npx tsx src/tests/download-ticket.test.ts` | **PASS (3/3)** | SHA-256 storage, expiry, single-use replay rejection, `?token=` rejection on `/documents` & `/download`, Bearer preserved |
| Payment Security Unit | `npx tsx src/tests/payment-security-unit.test.ts` | **PASS (6/6)** | All 6 payment & webhook security tests passed |
| Production CORS Unit | `npx tsx src/tests/production-cors-unit.test.ts` | **PASS (3/3)** | All 3 CORS tests passed |
| Public Registration Unit | `npx tsx src/tests/public-registration-unit.test.ts` | **PASS (4/4)** | All 4 registration & schema tests passed |
| WOPI Editor Tests | `npm run test:wopi` | **PASS (11/11)** | All 11 unit + HTTP WOPI tests passed |
| Document Permissions | `npx tsx src/tests/document-permissions.test.ts` | **PASS (6/6)** | All 6 document access control tests passed |
| Auth Integration | `npm run test:auth` | **DB BLOCKED (1/15)** | Scenario 6 (Zod validation) passed; remaining 14 require a live PostgreSQL database |
| TOTP MFA Integration | `npx tsx src/tests/totp-mfa.test.ts` | **DB BLOCKED** | Requires a live PostgreSQL database |
| Email OTP Integration | `npx tsx src/tests/email-otp-register.test.ts` | **DB BLOCKED** | Requires a live PostgreSQL database |
| Rate Limiting Integration | `npm run test:rate-limit` | **DB BLOCKED** | Requires a live PostgreSQL database |
| Subscription Integration | `npm run test:subscription` | **DB BLOCKED** | Requires a live PostgreSQL database |
| Payment Integration | `npm run test:payment` | **DB BLOCKED** | Requires a live PostgreSQL database |

---

## 7. Remaining Issues

1. **Live PostgreSQL Required for DB-Backed Integration Suites:** `test:auth`, `totp-mfa.test.ts`, `email-otp-register.test.ts`, `test:rate-limit`, `test:subscription`, and `test:payment` require a running PostgreSQL instance with `DATABASE_URL` configured and `20261221120000_add_download_tickets` applied (local `postgresql-x64-18` service is running, but no test database credentials or `.env` are configured in this workspace, and no real database was touched).
2. **Untouched Layers (Pending Phase 3+):** `ai-service/` (`ocr.py`, Gemini RAG, `build_cors_config`), `web-admin/` (`refreshInFlight`), and `mobile/` (`DownloadTicket` client methods & AI Chatbot/PDF fixes) have not been modified yet.
