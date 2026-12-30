# JM Vertex Doxs — Release Commit Scope & Git Diff Review

**Review Date:** December 27, 2026  
**Repository:** `C:\Users\aswin\AndroidStudioProjects\Vertex-Docs-Mobile-App-Development`  
**`git diff --check`:** `PASS` (exit code `0`, zero whitespace/conflict errors)  
**Secrets & Credentials Scan:** `PASS` (zero hardcoded secrets, passwords, API keys, or tokens in release-scoped files)

---

## 1. Release-Scoped Files Grouped by Feature

### Group 1: CI Release Workflow & Documentation
| File | Status | Change Summary |
|---|---|---|
| `.github/workflows/android-release.yml` | Untracked (New) | GitHub Actions workflow (`workflow_dispatch` + `push` to `main` for `mobile/**`) using `ubuntu-latest`, Java `17` (`temurin`), Flutter `3.47.8` (`stable`), `flutter pub get`, `flutter analyze --no-fatal-infos`, secret validation without printing, Base64 keystore decoding (`chmod 600`, `set +x`), `--dart-define=GOOGLE_WEB_CLIENT_ID=...`, `if: always()` cleanup of `key.properties` & `release.jks`, and APK artifact upload (`vertex-doxs-app-release-apk`). |
| `docs/reports/SECURE_RELEASE_BUILD_REPORT.md` | Untracked (New) | Documents CI inspection findings, preserved app ID/version/signing config, the 5 required GitHub Actions secrets, clipboard-only Base64 encoding command, and artifact download steps. |

### Group 2: Text Document Editor & Tests
| File | Status | Change Summary |
|---|---|---|
| `mobile/lib/features/text_editor/services/text_editor_service.dart` | Modified (`+7`) | Added `characterCount` and `wordCount` getters; preserved 50-step Undo/Redo, Find & Replace, encoding/line-ending state, and `format.isRtf` isolation. |
| `mobile/lib/features/text_editor/screens/text_editor_screen.dart` | Modified (`+243/-?`) | Switched `_save()` and `_saveAs()` to `LocalStorageService.writeBytesToManagedVault(...)` (quota check, collision-safe write, atomic swap, SHA-256), added 2s debounced auto-save draft timer, added live metadata/stats strip (Language, Line, Col, Words, Chars, Size, Modified date, Encoding), and replaced hardcoded light colors with `AppColors.*Color(context)` for dark mode. |
| `mobile/lib/features/documents/screens/documents_screen.dart` | Modified (`+47`) | Added `New Text Document` AppBar action (`_handleCreateTextDocument`) prompting for filename (default `Untitled.txt`) and launching `TextEditorScreen`. |
| `mobile/lib/features/dashboard/widgets/create_options_modal.dart` | Modified (`+21`) | Added `New Text Document` option in `CreateOptionsModal` launching `TextEditorScreen(title: 'Untitled.txt')`. |
| `mobile/test/text_editor_test.dart` | Modified (`+114/-?`) | Added unit/widget tests for `wordCount`/`characterCount`, plain-TXT RTF isolation, `writeBytesToManagedVault` UTF-8 CRLF + SHA-256 round-trip, dark mode, live stats, and draft recovery; added `_FakePathProviderPlatform` + async I/O pumping for the Save test. (`25/25` tests passing with `google_sign_in_test.dart`.) |

### Group 3: Google Sign-In & Environment Configuration
| File | Status | Change Summary |
|---|---|---|
| `backend/.env.production.example` | Modified (`+5`) | Documented `GOOGLE_WEB_CLIENT_ID` placeholder for production deployments. |
| `backend/.env.staging` | Gitignored (Local) | Added `GOOGLE_WEB_CLIENT_ID` placeholder (not committed to Git). |
| `backend/src/config/environment.ts` | Modified (`+15/-?`) | Trims `GOOGLE_WEB_CLIENT_ID` and validates in `superRefine` that any non-empty value is not a `YOUR_...` placeholder and ends with `.apps.googleusercontent.com`. |
| `mobile/.env.example` | Untracked (New) | Template documenting `GOOGLE_WEB_CLIENT_ID` (and optional `API_BASE_URL` / `APP_ENV`) for local Flutter builds. |
| `mobile/scripts/flutter_with_env.ps1` | Untracked (New) | PowerShell wrapper passing `--dart-define=GOOGLE_WEB_CLIENT_ID=...` from env / `mobile/.env` / `backend/.env` for `flutter run` and `flutter build`. |
| `mobile/scripts/flutter_with_env.bat` | Untracked (New) | Windows batch launcher delegating to `flutter_with_env.ps1`. |

### Group 4: PDF & Document Tools Screen
| File | Status | Change Summary |
|---|---|---|
| `mobile/lib/features/pdf_tools/screens/pdf_tools_screen.dart` | Modified (`+202/-?`) | Added `Most Used Tools (Top 10)` two-column grid first on the default **All** view (in exact requested order), updated the 10 descriptions, excluded those 10 from the remaining category sections below to avoid duplicates, and styled `'Open Tool'` with `AppColors.primaryColor(context)` green. |

### Group 5: Public Website & Legal Pages (`/docs`)
| File | Status | Change Summary |
|---|---|---|
| `docs/.nojekyll` | Untracked (New) | Disables Jekyll processing for GitHub Pages. |
| `docs/index.html` | Untracked (New) | Responsive JM Vertex Doxs public homepage grounded in verified app capabilities. |
| `docs/privacy/index.html` | Untracked (New) | Privacy Policy (`Version 1.0.0`) aligned with Express JWT, Google Sign-In, S3/Local Vault, Supabase PostgreSQL/Prisma, Razorpay, opt-in Cloud AI, and `DELETE /api/profile`. |
| `docs/terms/index.html` | Untracked (New) | Terms of Service (`Version 1.0.0`) covering acceptable use, ownership, liability, termination, and governance. |
| `docs/assets/logo.webp` | Untracked (New) | App icon copied from `mobile/android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.webp`. |
| `docs/assets/styles.css` | Untracked (New) | Responsive stylesheet using the JM Vertex green/white/deep-black palette. |
| `docs/assets/main.js` | Untracked (New) | Mobile navigation toggle script. |

---

## 2. Required Dependencies Between Files

1. **Text Editor:** `text_editor_screen.dart`, `documents_screen.dart`, `create_options_modal.dart`, and `text_editor_test.dart` depend on `text_editor_service.dart` (`wordCount`, `characterCount`) and `LocalStorageService.writeBytesToManagedVault`. They should be committed together.
2. **CI Release Workflow:** `.github/workflows/android-release.yml` depends on `mobile/android/app/build.gradle.kts` (`key.properties` + `keystores/release.jks`), `mobile/lib/core/config/api_config.dart` (`GOOGLE_WEB_CLIENT_ID`), and `mobile/test/text_editor_test.dart` passing if tests are run.
3. **Google Sign-In Config:** `mobile/scripts/flutter_with_env.ps1` + `.bat` + `mobile/.env.example` pair with `backend/.env.production.example` and `backend/src/config/environment.ts`.
4. **Public Website (`/docs`):** `docs/index.html`, `docs/privacy/index.html`, `docs/terms/index.html`, `docs/assets/*`, and `docs/.nojekyll` are self-contained and must be committed together so all relative links and assets resolve on GitHub Pages.

---

## 3. Unrelated Pre-Existing Changes (Must Remain Untouched)

The following modified/untracked files were already present in the working tree and are **outside** this release preparation scope—leave them unstaged/untouched:

- **Backend:** `backend/src/services/ollama.service.ts`, `backend/check-admin-account.ts`, `backend/scripts/`
- **Mobile Core & Config:** `mobile/android/app/src/debug/res/xml/network_security_config.xml`, `mobile/lib/core/config/api_config.dart` (pre-existing dev Wi-Fi default), `mobile/lib/core/network/api_client.dart`, `mobile/lib/core/network/dio_client.dart`, `mobile/lib/core/storage/preference_storage.dart`, `mobile/pubspec.yaml`
- **Mobile AI Chatbot Feature:** `mobile/lib/features/ai_assistant/providers/ai_assistant_provider.dart`, `ai_chat_screen.dart`, `vertex_ai_dashboard_screen.dart`, `ollama_api_service.dart`, `chatbot_models.dart`, `chatbot_document_chat_screen.dart`, `chatbot_image_screens.dart`, `chatbot_management_screens.dart`, `chatbot_storage_service.dart`, `mobile/test/chatbot_14_screens_test.dart`
- **Other Mobile Tests:** `mobile/test/dark_mode_contrast_test.dart`, `full_72_operations_evidence_test.dart`, `login_screen_layout_test.dart`, `pdf_editor_phases_test.dart`, `pdf_translator_multilingual_test.dart`, `pdf_viewer_scroll_and_edit_test.dart`, `phase6_tools_test.dart`, `phase7_account_test.dart`, `registration_consent_legal_test.dart`
- **Tooling / Workspace:** `.agents/`, `openspec/`, `package-lock.json`

---

## 4. Potential Risks & Notes

1. **Test-Only Transitive Imports:** `mobile/test/text_editor_test.dart` imports `path_provider_platform_interface` and `plugin_platform_interface` (transitive deps), which causes 2 `info`-level `depend_on_referenced_packages` lints—handled cleanly by `flutter analyze --no-fatal-infos` in `.github/workflows/android-release.yml`.
2. **GitHub Actions Secrets Prerequisite:** Pushing `.github/workflows/android-release.yml` to `main` will trigger the workflow if `mobile/**` changes; ensure all 5 secrets (`ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`, `GOOGLE_WEB_CLIENT_ID`) are configured in GitHub before running or pushing `mobile/` changes.
3. **CRLF/LF Line-Ending Warnings:** Git reported standard Windows CRLF/LF warnings on several files; `git diff --check` passed with `0` errors.

---

## 5. Recommended Focused Commit Groups

1. **`feat(mobile): prioritize Top 10 Most Used Tools on PDF Tools screen`**
   - `mobile/lib/features/pdf_tools/screens/pdf_tools_screen.dart`
2. **`feat(mobile): enhance TXT document editor with managed storage, stats, dark mode, and tests`**
   - `mobile/lib/features/text_editor/services/text_editor_service.dart`
   - `mobile/lib/features/text_editor/screens/text_editor_screen.dart`
   - `mobile/lib/features/documents/screens/documents_screen.dart`
   - `mobile/lib/features/dashboard/widgets/create_options_modal.dart`
   - `mobile/test/text_editor_test.dart`
3. **`chore(auth): standardize GOOGLE_WEB_CLIENT_ID build scripts and backend env validation`**
   - `backend/.env.production.example`
   - `backend/src/config/environment.ts`
   - `mobile/.env.example`
   - `mobile/scripts/flutter_with_env.ps1`
   - `mobile/scripts/flutter_with_env.bat`
4. **`ci(android): add secure GitHub Actions release APK workflow and build report`**
   - `.github/workflows/android-release.yml`
   - `docs/reports/SECURE_RELEASE_BUILD_REPORT.md`
5. **`docs(web): add JM Vertex Doxs public website and legal pages for GitHub Pages`**
   - `docs/.nojekyll`, `docs/index.html`, `docs/privacy/index.html`, `docs/terms/index.html`, `docs/assets/logo.webp`, `docs/assets/styles.css`, `docs/assets/main.js`
6. *(Optional, separate docs commit)* `docs/reports/RELEASE_COMMIT_SCOPE_REVIEW.md`
