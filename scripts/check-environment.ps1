<#
.SYNOPSIS
  Checks Windows development environment readiness for LingoTone AI Mobile.
.DESCRIPTION
  Read-only environment audit script. Never installs software, modifies ACLs,
  changes Registry, deletes files, or prints secrets.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Continue'
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path

$Results = [System.Collections.Generic.List[object]]::new()
function Add-Check {
  param(
    [string]$Item,
    [ValidateSet('PASS', 'WARNING', 'FAIL', 'NOT INSTALLED')]
    [string]$Status,
    [string]$Actual,
    [string]$Expected,
    [string]$Guidance = ''
  )
  $Results.Add([PSCustomObject]@{
    Item     = $Item
    Status   = $Status
    Actual   = $Actual
    Expected = $Expected
    Guidance = $Guidance
  })
}

Write-Host "=== LingoTone AI Mobile - Environment Check ===" -ForegroundColor Cyan
Write-Host "Repository Root: $RepoRoot"

# 1. Windows OS & Disk Space
$os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
if ($os) {
  Add-Check 'Windows OS' 'PASS' "$($os.Caption) ($($os.Version))" 'Windows 10/11 64-bit'
} else {
  Add-Check 'Windows OS' 'WARNING' 'Unable to query WMI/CIM' 'Windows 10/11 64-bit' 'Verify 64-bit Windows manually.'
}

$repoDrive = ([System.IO.Path]::GetPathRoot($RepoRoot)).TrimEnd('\')
foreach ($d in [System.IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady }) {
  $name = $d.Name.TrimEnd('\')
  if ($name -eq $repoDrive -or $name -eq 'C:') {
    $freeGb = [math]::Round($d.AvailableFreeSpace / 1GB, 2)
    $st = if ($freeGb -ge 10) { 'PASS' } elseif ($freeGb -ge 3) { 'WARNING' } else { 'FAIL' }
    Add-Check "Disk Space ($name)" $st "$freeGb GB free" '>= 10 GB recommended' 'Free up disk space for Gradle/Docker/Emulator.'
  }
}

# 2. Git & GitHub CLI
$gitCmd = Get-Command git -ErrorAction SilentlyContinue
if ($gitCmd) {
  $gitVer = (git --version 2>$null) -join ' '
  Add-Check 'Git' 'PASS' $gitVer 'Git >= 2.40'
} else {
  Add-Check 'Git' 'NOT INSTALLED' 'Missing' 'Git >= 2.40' 'Install Git for Windows.'
}

$ghCmd = Get-Command gh -ErrorAction SilentlyContinue
if ($ghCmd) {
  $ghVer = ((gh --version 2>$null) | Select-Object -First 1)
  $ghAuth = gh auth status 2>&1
  if ($LASTEXITCODE -eq 0) {
    Add-Check 'GitHub CLI' 'PASS' "$ghVer (authenticated)" 'gh authenticated'
  } else {
    Add-Check 'GitHub CLI' 'WARNING' "$ghVer (not logged in)" 'gh authenticated' 'Run: gh auth login'
  }
} else {
  Add-Check 'GitHub CLI' 'WARNING' 'Not installed' 'Optional (recommended)' 'Install GitHub CLI: winget install GitHub.cli'
}

# 3. Flutter & Dart SDK + Cache Write Permission
$flutterCmd = Get-Command flutter -ErrorAction SilentlyContinue
if ($flutterCmd) {
  $flutterRoot = Split-Path (Split-Path $flutterCmd.Source -Parent) -Parent
  $lockFile = Join-Path $flutterRoot 'bin\cache\flutter.bat.lock'
  $cacheDir = Split-Path $lockFile -Parent
  $canWriteCache = $false
  if (Test-Path $cacheDir) {
    try {
      $fs = [System.IO.File]::Open($lockFile, [System.IO.FileMode]::OpenOrCreate, [System.IO.FileAccess]::Write, [System.IO.FileShare]::ReadWrite)
      $fs.Close()
      $canWriteCache = $true
    } catch {
      $canWriteCache = $false
    }
  }
  if (-not $canWriteCache) {
    Add-Check 'Flutter Cache Write' 'FAIL' "Write denied at $cacheDir" 'Writable by current user' 'Ensure your Windows user has Modify permission on <FLUTTER_ROOT>\bin\cache.'
  } else {
    Add-Check 'Flutter Cache Write' 'PASS' "Writable ($cacheDir)" 'Writable by current user'
  }

  $flVerOut = (flutter --version 2>$null) -join "`n"
  if ($flVerOut -match 'Flutter\s+([0-9]+\.[0-9]+\.[0-9]+)') {
    $v = $Matches[1]
    $st = if ($v -eq '3.50.1') { 'PASS' } else { 'WARNING' }
    Add-Check 'Flutter SDK' $st "Flutter $v ($flutterRoot)" 'Flutter 3.50.1 (stable)' 'Recommended baseline is Flutter 3.50.1.'
  } else {
    Add-Check 'Flutter SDK' 'WARNING' 'Unable to parse version' 'Flutter 3.50.1' 'Run flutter --version manually.'
  }

  if ($flVerOut -match 'Dart\s+([0-9]+\.[0-9]+\.[0-9]+)') {
    $dv = $Matches[1]
    $st = if ($dv -eq '3.14.0') { 'PASS' } else { 'WARNING' }
    Add-Check 'Dart SDK' $st "Dart $dv" 'Dart 3.14.0' 'Bundled with Flutter 3.50.1.'
  }
} else {
  Add-Check 'Flutter SDK' 'NOT INSTALLED' 'Missing from PATH' 'Flutter 3.50.1 (stable)' 'Install Flutter 3.50.1 and add <FLUTTER_ROOT>\bin to PATH.'
}

# 4. Java JDK (PATH, JAVA_HOME, or Android Studio JBR)
$javaCmd = Get-Command java -ErrorAction SilentlyContinue
$jbrExe = @('C:\Program Files\Android\Android Studio\jbr\bin\java.exe', 'E:\Android\Android Studio\jbr\bin\java.exe', 'D:\Android\Android Studio\jbr\bin\java.exe') | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($javaCmd) {
  $jv = (java -version 2>&1 | Select-Object -First 1)
  Add-Check 'Java JDK (PATH)' 'PASS' "$jv" 'Java 17 - 25 (JBR 25 tested)'
} elseif ($env:JAVA_HOME -and (Test-Path (Join-Path $env:JAVA_HOME 'bin\java.exe'))) {
  $jv = (& (Join-Path $env:JAVA_HOME 'bin\java.exe') -version 2>&1 | Select-Object -First 1)
  Add-Check 'Java JDK (JAVA_HOME)' 'PASS' "$jv" 'Java 17 - 25 (JBR 25 tested)'
} elseif ($jbrExe) {
  $jv = (& $jbrExe -version 2>&1 | Select-Object -First 1)
  Add-Check 'Java JDK (Studio JBR)' 'PASS' "$jv" 'Java 17 - 25 (JBR 25 tested)'
} else {
  Add-Check 'Java JDK' 'WARNING' 'Not on PATH or JAVA_HOME' 'Android Studio JBR / JDK 17-25' 'Flutter can use Android Studio bundled JBR automatically.'
}

# 5. Android SDK, ADB, Emulator
$localPropsSdk = $null
$localPropsFile = Join-Path $RepoRoot 'android\local.properties'
if (Test-Path $localPropsFile) {
  $sdkLine = Get-Content $localPropsFile -ErrorAction SilentlyContinue | Where-Object { $_ -match '^sdk\.dir=' } | Select-Object -First 1
  if ($sdkLine) {
    $rawSdk = ($sdkLine -replace '^sdk\.dir=', '').Replace('\\', '\').Replace('\:', ':')
    if (Test-Path $rawSdk) { $localPropsSdk = $rawSdk }
  }
}
$sdkCandidates = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, $localPropsSdk, "$env:LOCALAPPDATA\Android\Sdk", 'C:\Android\Sdk', 'D:\Android\Sdk', 'E:\Android\Sdk') | Where-Object { $_ -and (Test-Path $_) }
$androidSdk = $sdkCandidates | Select-Object -First 1
if ($androidSdk) {
  Add-Check 'Android SDK' 'PASS' $androidSdk 'Android SDK installed'
  $adbExe = Join-Path $androidSdk 'platform-tools\adb.exe'
  if (Test-Path $adbExe) {
    $devs = (& $adbExe devices 2>$null) -join '; '
    Add-Check 'ADB' 'PASS' $adbExe 'platform-tools present' "Connected: $devs"
  } else {
    Add-Check 'ADB' 'FAIL' 'adb.exe missing' 'platform-tools\adb.exe' 'Install Android SDK Platform-Tools in Android Studio.'
  }

  $emuExe = Join-Path $androidSdk 'emulator\emulator.exe'
  if (Test-Path $emuExe) {
    $avds = (& $emuExe -list-avds 2>$null) -join ', '
    if ($avds) {
      Add-Check 'Android Emulator' 'PASS' "AVDs: $avds" 'At least 1 AVD'
    } else {
      Add-Check 'Android Emulator' 'WARNING' 'No AVD created' 'At least 1 AVD' 'Create an AVD in Android Studio Device Manager.'
    }
  } else {
    Add-Check 'Android Emulator' 'NOT INSTALLED' 'emulator.exe missing' 'Android Emulator installed' 'Install Android Emulator via Android Studio SDK Manager.'
  }
} else {
  Add-Check 'Android SDK' 'NOT INSTALLED' 'ANDROID_HOME/LOCALAPPDATA SDK not found' 'Android SDK 36+' 'Install Android Studio & Android SDK.'
}

# 6. WSL, Docker, PostgreSQL & Ports
$wslCmd = Get-Command wsl -ErrorAction SilentlyContinue
if ($wslCmd) {
  Add-Check 'WSL' 'PASS' 'wsl.exe available' 'WSL 2 enabled'
} else {
  Add-Check 'WSL' 'WARNING' 'wsl.exe not found' 'WSL 2 for Docker Desktop' 'Enable WSL2 if running Docker Desktop.'
}

$dockerCmd = Get-Command docker -ErrorAction SilentlyContinue
if ($dockerCmd) {
  $dVer = (docker --version 2>$null)
  $null = docker info 2>$null
  if ($LASTEXITCODE -eq 0) {
    Add-Check 'Docker Engine' 'PASS' "$dVer (running)" 'Docker Engine running'
    $pg = (docker ps --filter name=lingotone_postgres --format '{{.Names}} {{.Status}}' 2>$null)
    if ($pg) {
      Add-Check 'PostgreSQL Container' 'PASS' $pg 'lingotone_postgres healthy'
    } else {
      Add-Check 'PostgreSQL Container' 'WARNING' 'Not running' 'lingotone_postgres healthy' 'Run: scripts\setup-dev.ps1 or docker compose up -d'
    }
  } else {
    Add-Check 'Docker Engine' 'FAIL' "$dVer (daemon not running)" 'Docker Engine running' 'Start Docker Desktop and wait until Engine is ready.'
  }
} else {
  Add-Check 'Docker' 'NOT INSTALLED' 'docker not found' 'Docker Desktop + Compose' 'Install Docker Desktop for Windows.'
}

foreach ($port in @(5432, 8080)) {
  $conn = Get-NetTCPConnection -LocalPort $port -State Listen -ErrorAction SilentlyContinue
  if ($conn) {
    Add-Check "Port $port" 'PASS' "Listening (PID $($conn[0].OwningProcess))" "Local service port"
  } else {
    Add-Check "Port $port" 'WARNING' 'Not listening' 'Used by Postgres (5432) / Shelf (8080)'
  }
}

Write-Host ""
$Results | Format-Table -AutoSize Item, Status, Actual, Expected
$fails = @($Results | Where-Object { $_.Status -in @('FAIL', 'NOT INSTALLED') })
$warns = @($Results | Where-Object { $_.Status -eq 'WARNING' })

if ($fails.Count -gt 0 -or $warns.Count -gt 0) {
  Write-Host "=== Actionable Guidance ===" -ForegroundColor Yellow
  foreach ($r in ($fails + $warns)) {
    if ($r.Guidance) {
      Write-Host "[$($r.Status)] $($r.Item): $($r.Guidance)"
    }
  }
}

if ($fails.Count -gt 0) {
  Write-Host "`nEnvironment Check: FAIL ($($fails.Count) blocking issue(s))" -ForegroundColor Red
  exit 1
}
Write-Host "`nEnvironment Check: PASS (0 blocking issues, $($warns.Count) warning(s))" -ForegroundColor Green
exit 0
