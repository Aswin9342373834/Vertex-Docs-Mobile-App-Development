# Phase 14: AI Service Integration and Deployment Preparation Report

**Project:** Vertex Docs Mobile App Development  
**Branch:** `integration/ai-admin`  
**Date:** December 31, 2026  

---

## Final Verdict: `READY WITH CONDITIONS`

The Python FastAPI AI service (`ai-service/`) and its Node.js backend integration (`AiClient`, `AiService`, `/api/ai/documents/:id/ocr`, `/api/ai/conversations/:id/messages`) pass all **34** Python unit/API/OCR/RAG/security/layout-translation tests and all **11** backend AI/OCR/E2E integration assertions. Staging deployment is ready once Render Dashboard environment variables (`INTERNAL_SERVICE_SECRET`, `GEMINI_API_KEY`, `CORS_ORIGIN`, `AI_SERVICE_URL`) are configured and the container is deployed to verify live `tesseract-ocr` and live Gemini API connectivity.

---

## 1. Implementation Details & Files Changed

- **Verified Existing `ai-service/` Components:**
  - `app/main.py`: FastAPI app with `/health`, `/ingest`, `/rag/query`, `/ocr`, `/summarize`, `/translate`, `/translate-layout`, and fail-closed `build_cors_config()`.
  - `app/config.py`: `GEMINI_API_KEY`, `GEMINI_MODEL` (default `gemini-3.5-flash-lite`), `AI_PROVIDER` (`gemini` | `openai` | `ollama` | `local`), `EMBEDDING_PROVIDER`, `INTERNAL_SERVICE_SECRET` (>= 32 chars).
  - `app/services/ocr.py`: Real PDF (`%PDF-`), PNG (`\x89PNG\r\n\x1a\n`), and JPEG (`\xff\xd8\xff`) extraction, 25 MB limit (`413`), base64 validation (`400`), PyMuPDF digital extraction, and Tesseract OCR (`501` when absent — no fabricated text).
  - `app/services/rag.py`: `_build_grounded_prompt()`, `_answer_with_gemini()`, `[REDACTED_KEY]` sanitization, `503`/`502` production errors, local grounded fallback in dev/test, and `[Page X]` citations.
  - `app/security/auth.py`: `X-Internal-Secret` + `X-User-Id` enforcement.
- **Phase 14 Additions / Fixes:**
  - `ai-service/tests/test_ocr.py`: Added `test_ocr_processes_jpeg_with_runner` covering JPEG (`\xff\xd8\xff\xe0`) OCR extraction.
  - `ai-service/Dockerfile`: Updated `HEALTHCHECK` and `CMD` to honor Render's injected `${PORT:-8000}` (`python -m uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8000}`), preserving `tesseract-ocr`, `tesseract-ocr-eng`, and `tesseract-ocr-tam`.

---

## 2. Test Results

### Python AI Service (`ai-service/.venv`, `AI_PROVIDER=local`, `EMBEDDING_PROVIDER=local`)
- `python -m compileall -q app tests`: **PASS (`0`)**
- `pytest` (34 tests across 8 modules): **34 passed, 0 failed**:
  - `tests/test_ocr.py`: **6/6** (digital PDF, invalid base64, unsupported format, >25 MB `413`, PNG `ocr_runner`, JPEG `ocr_runner`)
  - `tests/test_rag.py`: **3/3** (no candidates, mock embedding retrieval, mocked Gemini provider)
  - `tests/test_security.py`: **5/5** (internal secret, user ID, production CORS wildcard/empty rejection)
  - `tests/test_api_endpoints.py`: **9/9** (`/health`, `/ingest`, `/rag/query`, `/ocr`, `/summarize`, `/translate`)
  - `tests/test_layout_pdf_translation.py`: **3/3** (English→Tamil, English→Hindi, dimension/empty validation)
  - `tests/test_chunking.py`: **3/3**
  - `tests/test_extraction.py`: **3/3**
  - `tests/test_retrieval.py`: **2/2**

### Backend-to-AI Integration (`backend/`, `NODE_ENV=test`)
- `phase4-ai-ocr-integration.test.ts`: **PASS (5/5)** (`AiClient.processOcr`, `501`, `504` timeout, URL sanitization, `runDocumentOcr`, `401`)
- `phase6-e2e-workflows.test.ts`: **PASS (6/6)** (Workflows A–F including OCR & grounded RAG with `[Page 1]` citation)

---

## 3. Render Staging Deployment Requirements & Remaining Blockers

1. **Set Render Dashboard Env Vars for `vertex-docs-ai-service-staging`:** `INTERNAL_SERVICE_SECRET` (matching backend), `GEMINI_API_KEY`, `CORS_ORIGIN` (`https://<vertex-docs-backend-staging>.onrender.com`), `ENVIRONMENT=production`, `AI_PROVIDER=gemini`, `EMBEDDING_PROVIDER=local`, `GEMINI_MODEL=gemini-3.5-flash-lite`, `TESSERACT_CMD=tesseract`.
2. **Set `AI_SERVICE_URL` on `vertex-docs-backend-staging`** to the deployed `vertex-docs-ai-service-staging` HTTPS URL.
3. **Unverified Live External Calls:** Live `tesseract` binary execution (Tesseract is not installed on the Windows dev host; installed in `ai-service/Dockerfile` for Render) and live Gemini API requests (mocked in tests).
4. **Free-Tier Cold Starts & RAM:** On Render `plan: free` (512 MB RAM, 15-min idle spin-down), wake `/health` before heavy OCR/RAG requests.
