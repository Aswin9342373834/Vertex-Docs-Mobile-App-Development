# Phase 9: Backend Dependency Security Remediation Report

**Branch:** `integration/ai-admin`  
**Base Commit:** `45ecc33` (`main`) + Phases 2–8  
**Date:** December 31, 2026  

---

## 1. Original Vulnerabilities & Exact Package Versions

From Phase 7 (`npm audit --omit=dev` in `backend/`), 6 vulnerabilities were reported:

| Package | Path | Severity | Phase 8 / 9 Outcome |
| :--- | :--- | :--- | :--- |
| `ws` (`8.23.0`) | `@google/genai@3.6.1 -> ws` | High (4 DoS advisories) | **FIXED** in Phase 8 via `npm audit fix` |
| `axios` (`1.21.0`) | `razorpay@2.9.8 -> axios` | Moderate (GHSA-26pv-57r2-4g6r) | **FIXED** in Phase 8 via `npm audit fix` |
| `semver` (`7.8.5`) | `jsonwebtoken@9.0.3 -> semver` | Moderate (GHSA-rfgr-cjwv-66j6) | **FIXED** in Phase 8 via `npm audit fix` |
| `image-size` (`1.2.1`) | `pptxgenjs@4.0.1 -> image-size@^1.2.1` | High (GHSA-5p2g-fcmc-qvqq, GHSA-w3rx-r6r6-pgpr) | **REMAINS** (mitigated; `image-size@2.x` has breaking CJS/ESM export change) |
| `xlsx` (`0.18.5`) | Direct (`xlsx@0.18.5`) | High (GHSA-4r6h-8v6p-xvw6 Prototype Pollution, GHSA-5pgg-2g8v-p4x9 ReDoS) | **REMAINS** (hardened in `PdfAdvancedService.excelToPdf()`; no upstream npm fix) |

---

## 2. Compatibility & Alternative Analysis

### A. `image-size@1.2.1` via `pptxgenjs@4.0.1`
- `pptxgenjs@4.0.1` depends on `image-size@^1.2.1` and calls `require('sizeof')` / `sizeOf(inImgUrl)` expecting the v1.x default CommonJS function export.
- `image-size@2.4.0` (`latest`) introduces breaking ESM/named-export changes (`{ imageSize }`), and `npm audit fix --force` would downgrade `pptxgenjs` to `4.0.0`.
- **Decision:** Keep `pptxgenjs@4.0.1` intact; never pass untrusted JXL/HEIF/ICNS images into `pptxgenjs` (our `pdfToPowerpoint` path only embeds internally generated PNG/JPEG images or text slides).

### B. `xlsx@0.18.5` vs. `exceljs`
- `xlsx` is used solely in `backend/src/services/pdf-advanced.service.ts`:
  - `excelToPdf()` (`xlsx.read` + `sheet_to_json`) — supports **both `.xls` (BIFF8) and `.xlsx` (OOXML)**.
  - `pdfToExcel()` (`book_new`, `aoa_to_sheet`, `book_append_sheet`, `xlsx.write`) — generates `.xlsx`.
- `exceljs` does **not** support legacy `.xls` (BIFF8) workbooks; replacing `xlsx` with `exceljs` would break `.xls` → PDF conversion.
- **Decision:** Preserve `xlsx@0.18.5` for `.xls` + `.xlsx` compatibility and apply strict input/parser hardening in `PdfAdvancedService.excelToPdf()`.

---

## 3. Changes Made in Phase 9

1. `backend/src/services/pdf-advanced.service.ts` (`excelToPdf()`):
   - Enforced 25 MB max workbook buffer size (`413 PayloadTooLarge`).
   - Enforced magic-byte structure validation before `xlsx.read()`: ZIP (`PK\x03\x04`) for `.xlsx` or OLE2 (`\xD0\xCF\x11\xE0\xA1\xB1\x1A\xE1`) for `.xls` (`400 BadRequest` otherwise).
   - Bounded parser options: `sheetRows: 5000`, max `20` worksheets, `cellFormula: false`, `cellHTML: false`, `cellStyles: false`.
   - Wrapped `xlsx.read()` in `try/catch` so SheetJS internal errors/stack traces are never exposed to clients.
2. `backend/src/tests/phase9-dependency-security.test.ts` *(New)*:
   - Tests rejection of disguised `<script>` payloads (`400`), empty (`400`) & >25 MB (`413`) buffers, corrupted `PK` payloads without internal error leakage, valid `.xlsx` → PDF conversion, `pdfToExcel()`, and `pdfToPowerpoint()` (`pptxgenjs`).

---

## 4. Test & Audit Results (`backend/`, `NODE_ENV=test`)

- `npm ci`: **PASS** (`324` packages, exit `0`)
- `npx tsc --noEmit` & `npm run build`: **PASS** (`0`)
- `phase9-dependency-security.test.ts`: **PASS (5/5)**
- `phase6-e2e-workflows.test.ts`: **PASS (6/6)**
- `phase4-ai-ocr-integration.test.ts`: **PASS (5/5)**
- `gemini-chatbot-unit.test.ts`: **PASS (4/4)**
- `download-ticket.test.ts`: **PASS (3/3)**
- `payment-security-unit.test.ts`: **PASS (6/6)**
- `production-cors-unit.test.ts`: **PASS (3/3)**
- `public-registration-unit.test.ts`: **PASS (4/4)**
- `npm run test:wopi`: **PASS (11/11)**
- `document-permissions.test.ts`: **PASS (6/6)**
- `npm audit --omit=dev`: **3 high** (`image-size` via `pptxgenjs`, `xlsx` — unchanged and honestly reported; 0 `ws`/`axios`/`semver` advisories remain).

---

## 5. Recommended Future Actions

1. Migrate `.xlsx` read/write to `exceljs` and route legacy `.xls` conversion through the isolated LibreOffice worker (`office-converter/`) when ready to retire `xlsx@0.18.5`.
2. Upgrade `pptxgenjs` once an upstream release adopts `image-size >= 2.0.3`.
