<#
.SYNOPSIS
  Sequential verification script for LingoTone AI Mobile (Flutter + Backend Dart).
.DESCRIPTION
  Executes Flutter and Backend checks sequentially (never concurrent Flutter CLI calls),
  uses lingotone_test for Backend PostgreSQL integration tests, and reports ExitCode,
  Duration, and PASS/FAIL/SKIP without printing secrets.
#>
[CmdletBinding()]
param(
  [switch]$SkipApk,
  [switch]$SkipBackendPg
)

$ErrorActionPreference = 'Continue'
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$Steps = [System.Collections.Generic.List[object]]::new()

function Invoke-Step {
  param(
    [string]$Name,
    [string]$WorkingDir,
    [scriptblock]$Command
  )
  Write-Host "`n>>> $Name" -ForegroundColor Cyan
  $sw = [System.Diagnostics.Stopwatch]::StartNew()
  Push-Location $WorkingDir
  try {
    & $Command
    $ec = $LASTEXITCODE
  } finally {
    Pop-Location
    $sw.Stop()
  }
  $dur = [math]::Round($sw.Elapsed.TotalSeconds, 2)
  $status = if ($ec -eq 0) { 'PASS' } else { 'FAIL' }
  $Steps.Add([PSCustomObject]@{
    Step     = $Name
    Status   = $status
    ExitCode = $ec
    Duration = "${dur}s"
  })
}

# Flutter sequential checks
Invoke-Step 'Flutter: pub get' $RepoRoot { flutter pub get }
Invoke-Step 'Flutter: dart format check' $RepoRoot { dart format --output=none --set-exit-if-changed lib test }
Invoke-Step 'Flutter: analyze' $RepoRoot { flutter analyze }
Invoke-Step 'Flutter: test' $RepoRoot { flutter test }
if (-not $SkipApk) {
  Invoke-Step 'Flutter: build apk --debug' $RepoRoot { flutter build apk --debug }
} else {
  $Steps.Add([PSCustomObject]@{ Step = 'Flutter: build apk --debug'; Status = 'SKIP'; ExitCode = '-'; Duration = '-' })
}

# Backend Dart sequential checks
$BackendDir = Join-Path $RepoRoot 'backend'
Invoke-Step 'Backend: dart pub get' $BackendDir { dart pub get }
Invoke-Step 'Backend: dart format check' $BackendDir { dart format --output=none --set-exit-if-changed . }
Invoke-Step 'Backend: dart analyze' $BackendDir { dart analyze }

if (-not $SkipBackendPg) {
  $null = docker info 2>$null
  if ($LASTEXITCODE -eq 0) {
    Invoke-Step 'Backend: db_health (local)' $BackendDir { dart run bin/db_health.dart }
    $env:RUN_PG_TESTS = 'true'
    $env:PGDATABASE = 'lingotone_test'
    $env:DB_ENV = 'test'
    Invoke-Step 'Backend: dart test (RUN_PG_TESTS=true, lingotone_test)' $BackendDir { dart test }
  } else {
    $Steps.Add([PSCustomObject]@{ Step = 'Backend: dart test (PostgreSQL)'; Status = 'SKIP'; ExitCode = '-'; Duration = '-' })
    Write-Warning 'Docker Engine not running: skipped PostgreSQL integration tests.'
  }
} else {
  $env:RUN_PG_TESTS = 'false'
  Invoke-Step 'Backend: dart test (unit only)' $BackendDir { dart test }
}

# Live Shelf Health (if listening)
try {
  $resp = Invoke-RestMethod -Uri 'http://127.0.0.1:8080/health' -TimeoutSec 2
  $Steps.Add([PSCustomObject]@{ Step = 'Live Shelf /health'; Status = 'PASS'; ExitCode = 0; Duration = '<1s' })
} catch {
  $Steps.Add([PSCustomObject]@{ Step = 'Live Shelf /health'; Status = 'SKIP'; ExitCode = '-'; Duration = '-' })
}

# Android Emulator / Device check
$sdkCandidates = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, "$env:LOCALAPPDATA\Android\Sdk", 'C:\Android\Sdk', 'D:\Android\Sdk', 'E:\Android\Sdk') | Where-Object { $_ -and (Test-Path $_) }
$androidSdk = $sdkCandidates | Select-Object -First 1
if ($androidSdk -and (Test-Path (Join-Path $androidSdk 'platform-tools\adb.exe'))) {
  $adb = Join-Path $androidSdk 'platform-tools\adb.exe'
  $devLines = (& $adb devices 2>$null | Select-String '\tdevice$')
  if ($devLines) {
    $Steps.Add([PSCustomObject]@{ Step = 'Android Emulator/Device Online'; Status = 'PASS'; ExitCode = 0; Duration = '<1s' })
    Write-Host "`n[MANUAL VERIFICATION REQUIRED] Run 'flutter run' on your active device/emulator to verify interactive UI & login flow." -ForegroundColor Yellow
  } else {
    $Steps.Add([PSCustomObject]@{ Step = 'Android Emulator/Device Online'; Status = 'SKIP'; ExitCode = '-'; Duration = '-' })
  }
}

Write-Host "`n=== Verification Summary ===" -ForegroundColor Cyan
$Steps | Format-Table -AutoSize

$failed = @($Steps | Where-Object { $_.Status -eq 'FAIL' })
if ($failed.Count -gt 0) {
  exit 1
}
exit 0
