# Phase 3: Python AI Service, Real OCR & Gemini RAG Integration Report

**Branch:** `integration/ai-admin`  
**Base Commit:** `45ecc33` (`main`) + Phase 2 Backend Security Changes  
**Source Integrated:** `admin-source/main` (`ea7c567`)  
**Date:** December 31, 2026  

---

## 1. Summary of Implemented Changes

Integrated real PDF/image OCR extraction, Gemini RAG provider support, and fail-closed production CORS into `ai-service/` from `admin-source/main`, while preserving `main`'s layout-aware PDF translation (`translate_layout.py`, `layout_pdf_translator.py`), `health.py` (`local_llm_base_url`), and all Phase 2 backend/Prisma changes.

---

## 2. Files Created & Modified

### Created
1. `ai-service/app/services/ocr.py` — Real PDF and image OCR pipeline (`process_ocr_document`, `find_tesseract_binary`, `run_tesseract_ocr`) with 25 MB payload limit, magic-byte validation, PyMuPDF digital text extraction, Tesseract OCR fallback (`501 Not Implemented` when Tesseract is absent), and no fabricated OCR text.
2. `ai-service/tests/test_ocr.py` — Dedicated OCR unit tests (digital PDF extraction, invalid base64 rejection, unsupported format rejection, >25 MB payload rejection `413`, and PNG OCR with mocked `ocr_runner`).

### Modified
1. `ai-service/app/schemas/models.py` — Added `file_base64: Optional[str] = None` and `file_name: Optional[str] = None` to `OcrRequest`.
2. `ai-service/app/api/jobs.py` — Replaced simulated OCR stub in `POST /ocr` with `process_ocr_document(...)` and enabled `rag_service.client` in production for `/summarize` and `/translate`.
3. `ai-service/app/config.py` — Added `GEMINI_API_KEY`, `GEMINI_MODEL` (default `gemini-3.5-flash-lite`), `has_gemini`, `is_gemini_ai`, updated `is_local_ai`, and updated `active_chat_model`.
4. `ai-service/app/services/rag.py` — Added `_build_grounded_prompt()`, `_answer_with_gemini()`, API-key sanitization (`AIza...` / `AQ....` → `[REDACTED_KEY]`), `429` quota handling (`503` in production), and `answer_query()` routing to Gemini when `AI_PROVIDER=gemini` and `GEMINI_API_KEY` is configured.
5. `ai-service/app/main.py` — Added `build_cors_config()` enforcing explicit trusted origins in production (never `*` with `allow_credentials=True`), while **preserving** `translate_layout_router` and all existing routes.
6. `ai-service/tests/test_api_endpoints.py` — Updated OCR endpoint tests to verify real digital PDF extraction, `400` on missing payload, `501` when Tesseract is missing on scanned PDFs, and `ocr_runner` execution.
7. `ai-service/tests/test_rag.py` — Added `test_rag_with_gemini_provider` using a mocked `httpx.AsyncClient`.
8. `ai-service/tests/test_security.py` — Added `test_production_cors_rejects_wildcard_and_credentials_combination`.

### Preserved Unchanged
- `ai-service/app/api/translate_layout.py`
- `ai-service/app/services/layout_pdf_translator.py`
- `ai-service/tests/test_layout_pdf_translation.py`
- `ai-service/app/api/health.py` (including `local_llm_base_url`)

---

## 3. OCR Implementation & Supported Formats

- **Formats:** PDF (`%PDF-`), PNG (`\x89PNG\r\n\x1a\n`), JPEG (`\xff\xd8\xff`). Unsupported formats return HTTP `400`.
- **Safety & Memory:** Strips `data:...;base64,` prefixes, rejects payloads exceeding 25 MB before decoding (HTTP `413`), rejects invalid base64 (HTTP `400`), and rejects empty/zero-page PDFs (HTTP `400`).
- **Execution:** Digital PDF pages with `>= 20` characters of embedded text are extracted directly via `pymupdf` (`is_ocr=False`). Scanned pages (or `force_ocr=True`) and PNG/JPEG images render at 200 DPI and invoke Tesseract (`TESSERACT_CMD` or `PATH`), returning HTTP `501` if Tesseract is not installed.

---

## 4. Gemini RAG & Provider Fallback Behaviour

- **Prompt Grounding:** `_build_grounded_prompt()` wraps retrieved chunks in `=== BEGIN UNTRUSTED DOCUMENT EXCERPTS ===` / `=== END UNTRUSTED DOCUMENT EXCERPTS ===` and instructs the model to cite `[Page X]` or respond `"I cannot find this information in the provided document."`.
- **Routing:** `answer_query()` routes to `_answer_with_gemini` (`AI_PROVIDER=gemini` with key), `_answer_with_openai` (`AI_PROVIDER=openai` with key), `_answer_with_ollama`, or the local grounded RAG engine.
- **Fallback & Error Handling:**
  - In **production** (`ENVIRONMENT=production`): Gemini `429` errors return `503` (`GEMINI_QUOTA_EXHAUSTED`); other upstream errors return `502` with API keys redacted.
  - In **development/test**: Missing keys or upstream failures fall back cleanly to `_generate_local_grounded_answer` (`provider="gemini-fallback"`).

---

## 5. Security & CORS Changes

- `build_cors_config()` in `ai-service/app/main.py` raises `RuntimeError` in production if `CORS_ORIGIN` is empty, contains `*`, or contains non-HTTP(S) origins.
- Development wildcard `*` keeps `allow_credentials=False`.
- `X-Internal-Secret` and `X-User-Id` authentication remain enforced via `verify_internal_secret`.

---

## 6. Tests Executed & Exact Results

Executed inside `ai-service/` using `.venv\Scripts\python.exe` with `PYTHONPATH=.`, `ENVIRONMENT=test`, `AI_PROVIDER=local`, `EMBEDDING_PROVIDER=local`, and an ephemeral test `INTERNAL_SERVICE_SECRET` (mocked Gemini HTTP responses, no real API key required):

| Check / Test Suite | Result | Details |
| :--- | :--- | :--- |
| `python -m compileall -q app tests` | **PASS** | Exit code `0` |
| `tests/test_ocr.py` | **PASS (5/5)** | Digital PDF, invalid base64, unsupported format, >25 MB `413`, PNG `ocr_runner` |
| `tests/test_rag.py` | **PASS (3/3)** | No candidates, mock embedding retrieval, mocked Gemini RAG provider |
| `tests/test_security.py` | **PASS (5/5)** | Internal secret/user-id checks + production CORS wildcard/empty rejection |
| `tests/test_api_endpoints.py` | **PASS (9/9)** | `/health`, `/ingest`, `/rag/query`, `/ocr` (missing/digital/501/runner), `/summarize`, `/translate` |
| `tests/test_layout_pdf_translation.py` | **PASS (3/3)** | English→Tamil, English→Hindi Devanagari fonts, layout validation |
| `tests/test_chunking.py` | **PASS (3/3)** | Heading extraction, large block splitting, provenance |
| `tests/test_extraction.py` | **PASS (3/3)** | Token count, PDF page extraction, blank PDF OCR flagging |
| `tests/test_retrieval.py` | **PASS (2/2)** | Cosine similarity, vector retriever ranking & filtering |
| **Total** | **33 passed (0 failed)** | Completed in 3.54s (1 Starlette `HTTP_413_REQUEST_ENTITY_TOO_LARGE` deprecation warning) |

---

## 7. Dependencies & Environment Variables

- **Dependencies:** No changes to `ai-service/requirements.txt` (all required packages were already listed; installed into gitignored `ai-service/.venv` for testing).
- **Environment Variables:**
  - `INTERNAL_SERVICE_SECRET` (required, >= 32 chars)
  - `AI_PROVIDER` (`gemini` | `openai` | `ollama` | `local`)
  - `GEMINI_API_KEY` (optional; required only when `AI_PROVIDER=gemini` in production)
  - `GEMINI_MODEL` (optional; default `gemini-3.5-flash-lite`)
  - `CORS_ORIGIN` (required explicit origin(s) in production)
  - `TESSERACT_CMD` (optional path to `tesseract` binary for scanned PDFs/images)

---

## 8. Unresolved Issues / Limitations

- Live Gemini API calls and live Tesseract binary execution were not run in this environment (mocked `httpx.AsyncClient` and `ocr_runner` were used per Phase 3 test guidelines).
- Phase 4+ (`web-admin/` and `mobile/`) has not been started.
