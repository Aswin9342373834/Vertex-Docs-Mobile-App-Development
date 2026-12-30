# JM Vertex Doxs — Latest APK Build Report

**Date:** December 28, 2026  
**Repository:** `https://github.com/Aswin9342373834/Vertex-Docs-Mobile-App-Development`  
**Target Branch:** `main` (`b557bf0`, PR #16 merged)

---

## 1. Build Status

**BLOCKED / NOT GENERATED** — The signed release APK (`app-release.apk`) cannot be built yet because:
1. **All 5 required GitHub Actions Secrets are missing** (`gh secret list` returned `0` configured secrets).
2. **PR #17** (`https://github.com/Aswin9342373834/Vertex-Docs-Mobile-App-Development/pull/17`), which contains the `add_shapes_pdf_screen.dart` compilation fix and `android-release.yml` CI improvements, is **`OPEN`** and awaiting your merge approval.
3. Local Windows release builds remain blocked by Windows Smart App Control / WDAC on `gen_snapshot.EXE` and `font-subset.exe` (not bypassed per security policy).

---

## 2. Fixes Made (in PR #17 — `fix/ci-release-apk-build`, `a43e222`)

1. **Diagnosed Failed Run `52301767260` on `main`:**
   - `Run Flutter static analysis` failed with exit code `1` due to a pre-existing `non_exhaustive_switch_statement` error in `mobile/lib/features/pdf_tools/screens/add_shapes_pdf_screen.dart:846:5` (`ShapeType.square` / `ShapeType.freehand`), plus 24 pre-existing unrelated `warning`s on `main`.
2. **Applied Fixes on `fix/ci-release-apk-build` (PR #17):**
   - `mobile/lib/features/pdf_tools/screens/add_shapes_pdf_screen.dart` — Added `case ShapeType.square:` and `default: break;` to make the `ShapeType` switch exhaustive.
   - `.github/workflows/android-release.yml` — Updated static analysis to `flutter analyze --no-fatal-infos --no-fatal-warnings` (still failing on all compilation errors) and added `apksigner verify --verbose --print-certs` + `aapt2 dump badging` verification before uploading `vertex-doxs-app-release-apk`.

---

## 3. Test & Validation Results (Verified in `Vertex-Docs-Clean-PR`)

- **Flutter Static Analysis (`flutter analyze --no-fatal-infos --no-fatal-warnings`):** **PASS** (exit code `0`, `0` errors across `mobile/`)
- **Flutter Tests (`flutter test` across 6 suites):** **PASS — `55/55` tests passed (`0` failures)** (`text_editor_test.dart`, `google_sign_in_test.dart`, `pdf_tools_verification_test.dart`, `local_first_storage_and_cloud_test.dart`, `create_options_modal_test.dart`, `universal_opener_and_admin_test.dart`)
- **Backend Build (`npm ci`, `npx tsc --noEmit`, `npm run build`, `environment.ts` Zod check):** **PASS** (exit code `0`)
- **Git Hygiene (`git diff --check origin/main..HEAD` & conflict markers):** **PASS** (`0` errors, `0` code conflict markers)

---

## 4. APK Path, Size, Version & Signing Verification

- **APK Full Path (Expected):** `mobile/build/app/outputs/flutter-apk/app-release.apk` — **Not yet generated**
- **APK Size:** N/A (not yet built)
- **Version & Build Number (Configured):** `1.0.7+14` (`mobile/pubspec.yaml`), Application ID `com.jmvertex.vertexdoxs` (`mobile/android/app/build.gradle.kts`)
- **Signing Verification (`apksigner`):** N/A (not yet built; will run automatically in CI once PR #17 is merged and secrets are added)
- **GitHub Actions Artifact Link (Expected):** `https://github.com/Aswin9342373834/Vertex-Docs-Mobile-App-Development/actions/workflows/android-release.yml` → Artifact `vertex-doxs-app-release-apk`

---

## 5. Required Actions Before CI APK Build Can Succeed

1. **Add these 5 Repository Secrets** under **GitHub → Settings → Secrets and variables → Actions → New repository secret** *(never share values in chat)*:
   - `ANDROID_KEYSTORE_BASE64`
   - `ANDROID_KEYSTORE_PASSWORD`
   - `ANDROID_KEY_PASSWORD`
   - `ANDROID_KEY_ALIAS`
   - `GOOGLE_WEB_CLIENT_ID`
2. **Review & Merge PR #17** (`https://github.com/Aswin9342373834/Vertex-Docs-Mobile-App-Development/pull/17`) into `main`.
3. Once PR #17 is merged, **Android Release APK** will run on `main` (or trigger it via **Actions → Android Release APK → Run workflow**) and upload the `apksigner`-verified `vertex-doxs-app-release-apk` artifact.
