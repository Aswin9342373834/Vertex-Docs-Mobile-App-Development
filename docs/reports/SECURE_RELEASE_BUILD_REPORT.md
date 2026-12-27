# Vertex Doxs — Secure CI-Based Android Release APK Build Report

## 1. Repository & CI Inspection Findings

- **Existing Workflows:** Prior to this task, `.github/` contained only `pull_request_template.md` and `ISSUE_TEMPLATE/bug_report.yml`. No `.github/workflows/` directory or Flutter Android release workflow existed.
- **Signing Hygiene:** `mobile/android/key.properties` and `mobile/android/keystores/release.jks` are properly excluded by `.gitignore` and are not tracked in Git.
- **Android Configuration Preserved:**
  - **Application ID / Namespace:** `com.jmvertex.vertexdoxs` (`mobile/android/app/build.gradle.kts`)
  - **Version & Build Number:** `1.0.7+14` (`mobile/pubspec.yaml`)
  - **Java Target:** Java `17` (`JavaVersion.VERSION_17`, `JvmTarget.JVM_17`)
  - **Flutter SDK:** `3.47.8` (`stable`, Dart `^3.13.7`)
  - **Google Sign-In:** Configured at build time via `--dart-define=GOOGLE_WEB_CLIENT_ID=...` (`mobile/lib/core/config/api_config.dart`)
- **Why CI Resolves the Local Blocker:** Running the release build on GitHub Actions (`ubuntu-latest`) avoids the local Windows Smart App Control / WDAC restriction on `gen_snapshot.EXE` and `font-subset.exe` without disabling Windows security controls.

---

## 2. Created Workflow

- **Workflow File:** `.github/workflows/android-release.yml`
- **Triggers:**
  - Manual run via `workflow_dispatch`
  - Push to `main` affecting `mobile/**` or `.github/workflows/android-release.yml`
- **Pipeline Steps:**
  1. Checks out the repository (`actions/checkout@v4`).
  2. Installs **Java 17** (`temurin` via `actions/setup-java@v4`).
  3. Installs **Flutter 3.47.8 (`stable`)** with caching (`subosito/flutter-action@v2`).
  4. Runs `flutter pub get` and `flutter analyze --no-fatal-infos` in `mobile/`.
  5. Validates all required GitHub Actions Secrets are present (without printing values).
  6. Decodes `ANDROID_KEYSTORE_BASE64` to `mobile/android/keystores/release.jks` and writes `mobile/android/key.properties` (`chmod 600`, `set +x`).
  7. Builds the signed release APK: `flutter build apk --release --dart-define="GOOGLE_WEB_CLIENT_ID=$GOOGLE_WEB_CLIENT_ID"`.
  8. Always removes `mobile/android/key.properties` and `mobile/android/keystores/release.jks` after the build (`if: always()`).
  9. Verifies `mobile/build/app/outputs/flutter-apk/app-release.apk` exists and uploads it as the `vertex-doxs-app-release-apk` workflow artifact (30-day retention).

---

## 3. Required GitHub Actions Secrets

Configure the following **Repository Secrets** in GitHub (**Settings → Secrets and variables → Actions → New repository secret**):

| Secret Name | Description |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | Base64-encoded contents of `mobile/android/keystores/release.jks` |
| `ANDROID_KEYSTORE_PASSWORD` | Keystore password (`storePassword` from `mobile/android/key.properties`) |
| `ANDROID_KEY_PASSWORD` | Key password (`keyPassword` from `mobile/android/key.properties`) |
| `ANDROID_KEY_ALIAS` | Key alias (`vertexdocs`) |
| `GOOGLE_WEB_CLIENT_ID` | Google Cloud Console Web OAuth 2.0 Client ID (`*.apps.googleusercontent.com`) |

### How to Copy `ANDROID_KEYSTORE_BASE64` Safely on Windows (Without Printing to Logs)

Run this PowerShell command locally to copy the Base64 keystore directly to your clipboard:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("mobile\android\keystores\release.jks")) | Set-Clipboard
```

Then paste directly into the `ANDROID_KEYSTORE_BASE64` secret field in GitHub.

---

## 4. Build & Download Instructions

1. Review and approve the changes, then commit and push `.github/workflows/android-release.yml` and `docs/reports/SECURE_RELEASE_BUILD_REPORT.md` to `main`.
2. Add the 5 secrets listed in Section 3 to GitHub Repository Secrets.
3. Open **GitHub → Actions → Android Release APK → Run workflow**.
4. Once the job completes, download the signed APK from the **Artifacts** section (`vertex-doxs-app-release-apk`), which contains `app-release.apk`.
