# Phase 4: Backend AI, OCR & PDF Integration Report

**Branch:** `integration/ai-admin`  
**Base Commit:** `45ecc33` (`main`) + Phase 2 & Phase 3 Changes  
**Sources Integrated:** `admin-source/main` (`ea7c567`) & `ai-source/main` (`f1cb955`)  
**Date:** December 31, 2026  

---

## 1. Architecture Summary

The Node.js/TypeScript backend now bridges cleanly to both the Python AI microservice (`ai-service`) and direct `AiProviderManager` (Gemini/OpenAI/Ollama) fallbacks, while preserving all existing document permissions, sharing, PDF summarizer, layout translation, and WOPI/Collabora features:

- **Primary RAG & OCR:** `AiClient` (`backend/src/lib/ai-client.ts`) communicates with `AI_SERVICE_URL` using `X-Internal-Secret` and `X-User-Id` headers, 10s/45s `AbortSignal.timeout` guards, payload validation, and internal-URL/secret sanitization.
- **Direct Provider Fallback:** When `ai-service` is offline or no document is attached, `AiService.postMessage()` (`backend/src/services/ai.service.ts`) falls back to `AiProviderManager.generateCompletion()` (Gemini/OpenAI/Ollama) with keyword-ranked document chunks and `[Page X]` citations, or returns `PENDING_AI_SERVICE` if no provider is configured.
- **Mobile Contract:** `mobile/lib/core/constants/api_endpoints.dart` and `mobile/lib/features/documents/services/document_api_service.dart` now expose `aiOcrDocument` and single-use `documentDownloadTicket` / `officeSessionDownloadTicket` endpoints without altering existing Flutter UI or conversation screens.

---

## 2. Files Created & Modified

### Created
1. `backend/src/tests/gemini-chatbot-unit.test.ts` — Tests `GEMINI_MODEL` default (`gemini-3.5-flash-lite`), `AQ.`/`AIza`/`Bearer` key redaction, `AssistantService.getStatus()`, and `AiService.postMessage()` fallback.
2. `backend/src/tests/phase4-ai-ocr-integration.test.ts` — Tests `AiClient.processOcr()` headers & `501` mapping, `AiClient.queryRag()` timeout (`504`) & URL sanitization, `AiService.runDocumentOcr()` format validation & owner-scoped chunk storage, and unauthenticated `POST /api/ai/documents/:id/ocr` rejection (`401`).

### Modified
1. `backend/src/lib/ai-client.ts` — Added `AbortSignal.timeout` (`10s` health / `45s` ingest, RAG, OCR), `TimeoutError` → `504`, `sanitizeClientError()` (redacting `AI_SERVICE_URL` & `INTERNAL_SERVICE_SECRET`), response shape validation, and `processOcr()`.
2. `backend/src/lib/ai-provider.ts` — Exposed `public static sanitizeErrorMessage()` with `AQ.` key redaction and updated `getGeminiModel()` fallback to `gemini-3.5-flash-lite` (preserving `main`'s Ollama tuning).
3. `backend/src/config/environment.ts` — Updated `GEMINI_MODEL` default to `gemini-3.5-flash-lite`.
4. `backend/src/services/ai.service.ts` — Added `AiProviderManager` fallback in `postMessage()` and `runDocumentOcr()` (validating PDF/PNG/JPEG, 25 MB limit, owner-scoped `DocumentChunk` persistence).
5. `backend/src/controllers/ai.controller.ts` — Added `AiController.ocrDocument()`.
6. `backend/src/routes/ai.routes.ts` — Added `POST /api/ai/documents/:id/ocr` (preserving all existing `/pdf/*` summarizer, question generator, and layout translation routes).
7. `backend/src/modules/assistant/services/assistant.service.ts` — Updated `getStatus()` to return `model: providerStatus.model` via `AiProviderManager.getProviderStatus()` and `maxTokens` `512`/`1024`.
8. `backend/src/middlewares/upload.middleware.ts` — Added `.hwp`, `.hwpx`, `.pages`, `.epub`, `.webp` to `allowedExtensions`.
9. `mobile/lib/core/constants/api_endpoints.dart` — Added `documentDownloadTicket`, `officeSessionDownloadTicket`, and `aiOcrDocument`.
10. `mobile/lib/features/documents/services/document_api_service.dart` — Added `requestDownloadTicket()` and `getTicketedDownloadUrl()`.

---

## 3. API Endpoints Integrated / Added

- `POST /api/ai/documents/:id/ocr` — Authenticated, owner-scoped OCR via Python `ai-service /ocr` (`forceOcr`, `language`), persisting extracted chunks to `DocumentChunk` under `(userId, documentId)`.
- `POST /api/ai/conversations/:id/messages` — Grounded RAG via `ai-service /rag/query` with `AiProviderManager` fallback.
- Mobile client helpers for `POST /api/documents/:id/download-ticket` and `POST /api/office/sessions/:sessionId/download-ticket`.

---

## 4. Security Checks

- All `/api/ai/*` routes enforce `authenticateToken` (Bearer-only, no `?token=` query params) and `documentId` ownership (`DocumentService.getDocumentBuffer(documentId, userId)` / `where: { id, userId }`).
- `AiClient` forwards `X-Internal-Secret` and `X-User-Id`, never logs document contents or tokens, and strips internal service URLs/secrets from client error messages.
- `AiProviderManager.sanitizeErrorMessage()` redacts `GEMINI_API_KEY`, `OPENAI_API_KEY`, `OLLAMA_API_KEY`, `AIza*`, `AQ.*`, `sk-*`, `?key=`, and `Bearer` tokens.
- Existing `DocumentPermission`, `shareToken`, `requireAal2`, and WOPI session checks remain intact.

---

## 5. Test Results

### Backend (`backend/`, `NODE_ENV=test`, ephemeral test env vars)
| Check / Suite | Result | Details |
| :--- | :--- | :--- |
| `npx tsc --noEmit` | **PASS** | Exit code `0` |
| `npm run build` | **PASS** | Exit code `0` |
| `phase4-ai-ocr-integration.test.ts` | **PASS (5/5)** | `AiClient.processOcr`, `501` mapping, `504` timeout, URL sanitization, `runDocumentOcr`, `401` auth |
| `gemini-chatbot-unit.test.ts` | **PASS (4/4)** | `GEMINI_MODEL`, `AQ.`/`AIza` redaction, `AssistantService.getStatus`, `AiService.postMessage` fallback |
| `download-ticket.test.ts` | **PASS (3/3)** | Single-use tickets, expiry, `?token=` rejection |
| `payment-security-unit.test.ts` | **PASS (6/6)** | Payment signatures, webhooks, refunds, prod sandbox block |
| `production-cors-unit.test.ts` | **PASS (3/3)** | Fail-closed production CORS |
| `public-registration-unit.test.ts` | **PASS (4/4)** | `ALLOW_PUBLIC_REGISTRATION` & mass-assignment protection |
| `npm run test:wopi` | **PASS (11/11)** | WOPI Office Editor unit + HTTP tests |
| `document-permissions.test.ts` | **PASS (6/6)** | Document access control & sharing permissions |

### Python AI Service (`ai-service/.venv`, `AI_PROVIDER=local`, `EMBEDDING_PROVIDER=local`)
- `pytest` across `test_ocr.py`, `test_rag.py`, `test_security.py`, `test_api_endpoints.py`, `test_layout_pdf_translation.py`, `test_chunking.py`, `test_extraction.py`, `test_retrieval.py`: **33 passed, 0 failed** in `2.92s`.

---

## 6. Environment Variables

- `AI_SERVICE_URL` (Python AI service base URL)
- `INTERNAL_SERVICE_SECRET` (>= 32 chars shared secret)
- `GEMINI_API_KEY`, `GEMINI_MODEL` (default `gemini-3.5-flash-lite`), `GEMINI_TIMEOUT_MS`
- `OPENAI_API_KEY`, `OLLAMA_BASE_URL`, `OLLAMA_API_KEY`, `AI_PROVIDER`

---

## 7. Remaining Limitations

- DB-backed integration tests (`test:auth`, `totp-mfa.test.ts`, `email-otp-register.test.ts`, `test:rate-limit`, `test:subscription`, `test:payment`) remain unexecuted until a test PostgreSQL database is configured and `20261221120000_add_download_tickets` is applied.
- Phase 5 (`web-admin/` `refreshInFlight` and remaining `mobile/` AI Assistant/PDF tool updates) has not been started.
