<#
.SYNOPSIS
    Runs Flutter commands (`run`, `build apk`, `build appbundle`, etc.) with
    required `--dart-define=GOOGLE_WEB_CLIENT_ID=...` injected safely.

.DESCRIPTION
    Resolves GOOGLE_WEB_CLIENT_ID (and optional API_BASE_URL / APP_ENV) from:
      1. Current process environment variables
      2. mobile/.env (local, gitignored)
      3. backend/.env (local, gitignored — fallback for GOOGLE_WEB_CLIENT_ID only)
    Never prints or hardcodes secrets.

.EXAMPLE
    .\mobile\scripts\flutter_with_env.ps1 run
    .\mobile\scripts\flutter_with_env.ps1 build apk --release
    .\mobile\scripts\flutter_with_env.ps1 build appbundle --release
#>

param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$FlutterArgs
)

$ErrorActionPreference = "Stop"

if (-not $FlutterArgs -or $FlutterArgs.Count -eq 0) {
    Write-Host "Usage: .\scripts\flutter_with_env.ps1 <flutter args...>" -ForegroundColor Yellow
    Write-Host "Examples:"
    Write-Host "  .\scripts\flutter_with_env.ps1 run"
    Write-Host "  .\scripts\flutter_with_env.ps1 build apk --release"
    exit 1
}

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$mobileDir = Split-Path -Parent $scriptDir
$repoRoot = Split-Path -Parent $mobileDir

function Read-EnvMap([string]$path) {
    $map = @{}
    if (-not (Test-Path $path)) { return $map }
    foreach ($line in Get-Content $path) {
        $trimmed = $line.Trim()
        if ($trimmed -eq "" -or $trimmed.StartsWith("#")) { continue }
        if ($trimmed -match '^([A-Za-z0-9_]+)=(.*)$') {
            $k = $matches[1].Trim()
            $v = $matches[2].Trim()
            if (($v.StartsWith('"') -and $v.EndsWith('"')) -or ($v.StartsWith("'") -and $v.EndsWith("'"))) {
                $v = $v.Substring(1, $v.Length - 2)
            }
            $map[$k] = $v
        }
    }
    return $map
}

$mobileEnv = Read-EnvMap (Join-Path $mobileDir ".env")
$backendEnv = Read-EnvMap (Join-Path $repoRoot "backend\.env")

$googleWebClientId = $env:GOOGLE_WEB_CLIENT_ID
if ([string]::IsNullOrWhiteSpace($googleWebClientId)) { $googleWebClientId = $mobileEnv["GOOGLE_WEB_CLIENT_ID"] }
if ([string]::IsNullOrWhiteSpace($googleWebClientId)) { $googleWebClientId = $backendEnv["GOOGLE_WEB_CLIENT_ID"] }

if ([string]::IsNullOrWhiteSpace($googleWebClientId) -or $googleWebClientId.StartsWith("YOUR_")) {
    Write-Error "GOOGLE_WEB_CLIENT_ID is not configured. Set `$env:GOOGLE_WEB_CLIENT_ID or add it to mobile\.env (see mobile\.env.example)."
    exit 1
}

$dartDefines = @("--dart-define=GOOGLE_WEB_CLIENT_ID=$googleWebClientId")

$apiBaseUrl = $env:API_BASE_URL
if ([string]::IsNullOrWhiteSpace($apiBaseUrl)) { $apiBaseUrl = $mobileEnv["API_BASE_URL"] }
if (-not [string]::IsNullOrWhiteSpace($apiBaseUrl)) {
    $dartDefines += "--dart-define=API_BASE_URL=$apiBaseUrl"
}

$appEnv = $env:APP_ENV
if ([string]::IsNullOrWhiteSpace($appEnv)) { $appEnv = $mobileEnv["APP_ENV"] }
if (-not [string]::IsNullOrWhiteSpace($appEnv)) {
    $dartDefines += "--dart-define=APP_ENV=$appEnv"
}

Push-Location $mobileDir
try {
    Write-Host "Running: flutter $($FlutterArgs -join ' ') [--dart-define=GOOGLE_WEB_CLIENT_ID=<configured>]" -ForegroundColor Cyan
    & flutter @FlutterArgs @dartDefines
    exit $LASTEXITCODE
} finally {
    Pop-Location
}
