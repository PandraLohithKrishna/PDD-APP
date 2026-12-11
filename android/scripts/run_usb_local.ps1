<#
.SYNOPSIS
    Configures ADB USB port reversal (tcp:5000 -> tcp:5000) and launches the
    BorderPass Flutter app in debug mode with API_ENV=local (http://localhost:5000/api).

.EXAMPLE
    .\scripts\run_usb_local.ps1
    .\scripts\run_usb_local.ps1 -SetupOnly
    .\scripts\run_usb_local.ps1 -DeviceId R58X123ABC -SkipBackendCheck
#>
param(
    [string]$DeviceId = '',
    [switch]$SetupOnly,
    [switch]$SkipBackendCheck
)

$ErrorActionPreference = 'Stop'
$flutterRootDir = Split-Path -Parent $PSScriptRoot
$localPropsPath = Join-Path $flutterRootDir 'android\local.properties'

function Read-LocalProperty {
    param([string]$Key)
    if (-not (Test-Path $localPropsPath)) { return $null }
    foreach ($line in Get-Content $localPropsPath) {
        if ($line -match "^\s*$([regex]::Escape($Key))\s*=\s*(.+)$") {
            $raw = $matches[1].Trim()
            # Unescape Java properties path separators (e.g. C\:\\Sdk -> C:\Sdk)
            return ($raw -replace '\\:', ':' -replace '\\\\', '\')
        }
    }
    return $null
}

function Resolve-AdbPath {
    $onPath = Get-Command adb -ErrorAction SilentlyContinue
    if ($onPath) { return $onPath.Source }

    $candidates = @()
    if ($env:ANDROID_SDK_ROOT) {
        $candidates += (Join-Path $env:ANDROID_SDK_ROOT 'platform-tools\adb.exe')
    }
    if ($env:ANDROID_HOME) {
        $candidates += (Join-Path $env:ANDROID_HOME 'platform-tools\adb.exe')
    }
    if ($env:LOCALAPPDATA) {
        $candidates += (Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools\adb.exe')
    }
    $sdkProp = Read-LocalProperty -Key 'sdk.dir'
    if ($sdkProp) {
        $candidates += (Join-Path $sdkProp 'platform-tools\adb.exe')
    }

    foreach ($c in $candidates | Select-Object -Unique) {
        if ($c -and (Test-Path $c)) { return $c }
    }
    return $null
}

function Resolve-FlutterPath {
    $onPathBat = Get-Command flutter.bat -ErrorAction SilentlyContinue
    if ($onPathBat) { return $onPathBat.Source }
    $onPath = Get-Command flutter -ErrorAction SilentlyContinue
    if ($onPath) { return $onPath.Source }

    $candidates = @()
    if ($env:FLUTTER_ROOT) {
        $candidates += (Join-Path $env:FLUTTER_ROOT 'bin\flutter.bat')
    }
    $flutterProp = Read-LocalProperty -Key 'flutter.sdk'
    if ($flutterProp) {
        $candidates += (Join-Path $flutterProp 'bin\flutter.bat')
    }

    foreach ($c in $candidates | Select-Object -Unique) {
        if ($c -and (Test-Path $c)) { return $c }
    }
    return $null
}

Write-Host '=== BorderPass USB Physical-Device Debug Setup ===' -ForegroundColor Cyan

# 1. Locate ADB
$adb = Resolve-AdbPath
if (-not $adb) {
    Write-Host '[ERROR] Could not locate adb.exe.' -ForegroundColor Red
    Write-Host 'Set ANDROID_SDK_ROOT or ANDROID_HOME, add Android SDK platform-tools to PATH,'
    Write-Host 'or install Android SDK Platform-Tools in Android Studio SDK Manager.'
    exit 1
}
Write-Host "[OK] ADB: $adb" -ForegroundColor Green

# 2. Check USB device connection
$rawDevices = & $adb devices 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] Failed to query ADB devices: $rawDevices" -ForegroundColor Red
    exit 1
}

$readyDevices = @()
$pendingStates = @()
foreach ($line in $rawDevices) {
    $trimmed = $line.Trim()
    if (-not $trimmed -or $trimmed.StartsWith('List of devices') -or $trimmed.StartsWith('*')) {
        continue
    }
    if ($trimmed -match '^([^\s]+)\s+device$') {
        $readyDevices += $matches[1]
    } elseif ($trimmed -match '^([^\s]+)\s+([^\s]+)$') {
        $pendingStates += "$($matches[1]) ($($matches[2]))"
    }
}

if ($readyDevices.Count -eq 0) {
    Write-Host '[ERROR] No authorized Android device is connected over ADB.' -ForegroundColor Red
    if ($pendingStates.Count -gt 0) {
        Write-Host ("Detected unready device(s): " + ($pendingStates -join ', ')) -ForegroundColor Yellow
        Write-Host 'If status is "unauthorized", unlock your phone and accept the USB debugging prompt.'
    } else {
        Write-Host 'Connect your phone with a data-capable USB cable and enable Settings -> Developer options -> USB debugging.'
    }
    exit 1
}

$targetSerial = $DeviceId.Trim()
if ($targetSerial) {
    if ($readyDevices -notcontains $targetSerial) {
        Write-Host "[ERROR] Requested device '$targetSerial' is not in ready devices: $($readyDevices -join ', ')" -ForegroundColor Red
        exit 1
    }
} else {
    $physicalDevices = @($readyDevices | Where-Object { $_ -notlike 'emulator-*' })
    if ($physicalDevices.Count -ge 1) {
        $targetSerial = $physicalDevices[0]
        if ($physicalDevices.Count -gt 1) {
            Write-Host "[WARN] Multiple physical phones attached ($($physicalDevices -join ', ')); using $targetSerial. Pass -DeviceId to choose another." -ForegroundColor Yellow
        }
    } else {
        $targetSerial = $readyDevices[0]
        Write-Host "[WARN] Only an emulator ($targetSerial) is attached. Plug in a physical phone over USB for physical-device testing." -ForegroundColor Yellow
    }
}
Write-Host "[OK] Target Device: $targetSerial" -ForegroundColor Green

# 3. Apply and confirm adb reverse tcp:5000 tcp:5000
Write-Host 'Configuring ADB reverse tunnel (phone localhost:5000 -> computer localhost:5000)...'
$revOut = & $adb -s $targetSerial reverse tcp:5000 tcp:5000 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] 'adb reverse tcp:5000 tcp:5000' failed: $revOut" -ForegroundColor Red
    Write-Host 'Check USB cable connection and re-enable USB debugging if needed.'
    exit 1
}

$revList = & $adb -s $targetSerial reverse --list 2>&1
if (-not ($revList -match 'tcp:5000\s+tcp:5000')) {
    Write-Host "[ERROR] ADB reverse confirmation failed. Current mappings: $revList" -ForegroundColor Red
    exit 1
}
Write-Host '[OK] Confirmed ADB reverse mapping: tcp:5000 -> tcp:5000' -ForegroundColor Green

# 4. Check local Flask backend reachability
if (-not $SkipBackendCheck) {
    try {
        $health = Invoke-WebRequest -Uri 'http://127.0.0.1:5000/api/health' -UseBasicParsing -TimeoutSec 3
        Write-Host "[OK] Local backend reachable on http://127.0.0.1:5000/api/health (HTTP $($health.StatusCode))" -ForegroundColor Green
    } catch {
        $resp = $_.Exception.Response
        if ($resp) {
            $code = [int]$resp.StatusCode
            if ($code -eq 503) {
                Write-Host '[WARN] Flask backend is running on port 5000, but MySQL database is unreachable (HTTP 503). Start MySQL before signing in.' -ForegroundColor Yellow
            } else {
                Write-Host "[WARN] Backend responded HTTP $code on http://127.0.0.1:5000/api/health." -ForegroundColor Yellow
            }
        } else {
            Write-Host '[ERROR] Flask backend is not listening on http://127.0.0.1:5000.' -ForegroundColor Red
            Write-Host 'Start the backend first in another terminal:'
            Write-Host '  cd ..\backend && python app.py'
            Write-Host '(Or pass -SkipBackendCheck to run the UI anyway.)'
            exit 1
        }
    }
}

if ($SetupOnly) {
    Write-Host '[DONE] USB tunnel ready. You can now click Run in Android Studio (with --dart-define=API_ENV=local).' -ForegroundColor Cyan
    exit 0
}

# 5. Locate Flutter and launch app in debug mode with API_ENV=local
$flutter = Resolve-FlutterPath
if (-not $flutter) {
    Write-Host '[ERROR] Could not locate flutter / flutter.bat.' -ForegroundColor Red
    Write-Host 'Add Flutter bin directory to PATH or set FLUTTER_ROOT.'
    exit 1
}
Write-Host "[OK] Flutter: $flutter" -ForegroundColor Green
Write-Host "Launching BorderPass on $targetSerial with --dart-define=API_ENV=local (http://localhost:5000/api)..." -ForegroundColor Cyan

Set-Location $flutterRootDir
& $flutter run -d $targetSerial --dart-define=API_ENV=local
exit $LASTEXITCODE
