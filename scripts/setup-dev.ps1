<#
.SYNOPSIS
  Safe, idempotent local development setup for LingoTone AI Mobile.
.DESCRIPTION
  Runs environment checks, creates missing .env files from .env.example without
  overwriting existing files, installs Flutter/Dart dependencies, and optionally
  starts Docker PostgreSQL and runs migrations.
#>
[CmdletBinding()]
param(
  [switch]$SkipDocker,
  [switch]$RunMigrations
)

$ErrorActionPreference = 'Stop'
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
Set-Location $RepoRoot

Write-Host "=== Step 1: Environment Check ===" -ForegroundColor Cyan
& (Join-Path $PSScriptRoot 'check-environment.ps1')
if ($LASTEXITCODE -ne 0) {
  Write-Warning "Environment check reported blocking issues. Resolve FAIL items before continuing."
}

Write-Host "`n=== Step 2: Check .env files (no overwrite) ===" -ForegroundColor Cyan
$envPairs = @(
  @{ Example = 'database\.env.example'; Target = 'database\.env' },
  @{ Example = 'backend\.env.example';  Target = 'backend\.env' }
)
foreach ($pair in $envPairs) {
  $ex = Join-Path $RepoRoot $pair.Example
  $tg = Join-Path $RepoRoot $pair.Target
  if (Test-Path $tg) {
    Write-Host "[OK] $($pair.Target) already exists (preserved)." -ForegroundColor Green
  } elseif (Test-Path $ex) {
    Copy-Item $ex $tg
    Write-Host "[CREATED] $($pair.Target) from $($pair.Example). Update placeholder secrets locally before production/OAuth use." -ForegroundColor Yellow
  }
}

Write-Host "`n=== Step 3: Flutter & Backend Pub Dependencies ===" -ForegroundColor Cyan
flutter pub get
if ($LASTEXITCODE -ne 0) { throw "flutter pub get failed with exit code $LASTEXITCODE" }

Push-Location (Join-Path $RepoRoot 'backend')
try {
  dart pub get
  if ($LASTEXITCODE -ne 0) { throw "backend dart pub get failed with exit code $LASTEXITCODE" }
} finally {
  Pop-Location
}

if (-not $SkipDocker) {
  Write-Host "`n=== Step 4: Docker PostgreSQL ===" -ForegroundColor Cyan
  $null = docker info 2>$null
  if ($LASTEXITCODE -eq 0) {
    Push-Location (Join-Path $RepoRoot 'database')
    try {
      docker compose up -d
      Write-Host "Waiting for lingotone_postgres healthcheck..."
      for ($i = 0; $i -lt 20; $i++) {
        $st = docker inspect -f '{{.State.Health.Status}}' lingotone_postgres 2>$null
        if ($st -eq 'healthy') { break }
        Start-Sleep -Seconds 2
      }
      $finalSt = docker inspect -f '{{.State.Health.Status}}' lingotone_postgres 2>$null
      Write-Host "lingotone_postgres status: $finalSt"
    } finally {
      Pop-Location
    }

    if ($RunMigrations) {
      Write-Host "`n=== Step 5: Database Migrations ===" -ForegroundColor Cyan
      Push-Location (Join-Path $RepoRoot 'backend')
      try {
        dart run bin/migrate.dart
        if ($LASTEXITCODE -ne 0) { throw "migrate.dart failed with exit code $LASTEXITCODE" }
      } finally {
        Pop-Location
      }
    } else {
      Write-Host "Tip: Run 'cd backend; dart run bin/migrate.dart' when ready to apply schema migrations." -ForegroundColor Gray
    }
  } else {
    Write-Warning "Docker Engine is not running. Start Docker Desktop, then re-run setup-dev.ps1."
  }
}

Write-Host "`n=== Next Steps ===" -ForegroundColor Cyan
Write-Host "1. Start Backend: cd backend; dart run bin/server.dart"
Write-Host "2. Verify Health: http://127.0.0.1:8080/health (Host) or http://10.0.2.2:8080/health (Android Emulator)"
Write-Host "3. Run Verification: .\scripts\verify-project.ps1"
