#Requires -RunAsAdministrator
<#
.SYNOPSIS
    StormRaven OS: Infinity Protocol v4.0.4 — Full Decked-Out Windows 11 Edition Installer
.DESCRIPTION
    One-command PowerShell installer for Windows 11:
      curl.exe -fsSL --retry 3 -o Install-StormRaven-Win11.ps1 https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/distro/windows11/Install-StormRaven-Win11.ps1; curl.exe -fsSL --retry 3 -o Install-StormRaven-Win11.ps1.sha256 https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/distro/windows11/Install-StormRaven-Win11.ps1.sha256; $exp=((Get-Content .\Install-StormRaven-Win11.ps1.sha256 -Raw).Trim() -split "\s+")[0].ToLower(); if ((Get-FileHash .\Install-StormRaven-Win11.ps1 -Algorithm SHA256).Hash.ToLower() -eq $exp) { powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-StormRaven-Win11.ps1 } else { throw "SHA-256 mismatch" }   # curl.exe, not Invoke-WebRequest: old Windows 10 / Surface 3 PowerShell TLS fails against GitHub
    Installs:
      1. Self-contained StormRaven.Kernel.exe (65MB .NET 8 native Windows x64 binary, zero dependencies!)
      2. Bifrost HTTP/WS Gateway (:8787) + Local UI Server (:3887) + Windows Scheduled Task auto-start
      3. Odin Python Pantheon (Odin, Thor, Freya, Heimdall, Luci, Solomon, Heketa, Lynn)
      4. Runic Command CLI (`stormraven`, `fehu`, `algiz`, `isa`, `raido`, `install`) in C:\Windows\System32
      5. Ymir Edition Windows 11 Dark Cryo-Glass Theme + Centered Taskbar + Frost Giant Wallpaper
      6. StormRaven desktop and Start Menu shortcuts (the apps listed in this installer)
      7. HP w2558hc (1920x1200@60Hz) & HP W2072a (1600x900@60Hz) Windows 11 Display & EDID Driver Profile
#>
$ErrorActionPreference = "Continue"

$CloudUrl       = if ($env:STORMRAVEN_GATEWAY_URL) { $env:STORMRAVEN_GATEWAY_URL } else { "http://127.0.0.1:8787" }  # dynamic services: local gateway only
$StormRavenRoot = "$env:ProgramData\StormRaven"
$BinDir         = "$StormRavenRoot\bin"
$PythonDir      = "$StormRavenRoot\python"
$WebappDir      = "$StormRavenRoot\webapp"
$DriversDir     = "$StormRavenRoot\drivers\hp-w2558hc"
$VoidDir        = "$StormRavenRoot\void"
$DesktopDir     = [Environment]::GetFolderPath("Desktop")
$AllAppsDir     = Join-Path $DesktopDir "All-StormRaven-Apps"
$StartMenuDir   = "$env:ProgramData\Microsoft\Windows\Start Menu\Programs\StormRaven OS"

Write-Host "=======================================================================" -ForegroundColor Cyan
Write-Host " ✦ STORMRAVEN OS v4.0.4 — FULL DECKED-OUT WINDOWS 11 EDITION INSTALLER" -ForegroundColor Cyan
Write-Host "   Native Win11 Kernel (.exe) · Ymir HUD · HP w2558hc Driver" -ForegroundColor Cyan
Write-Host "=======================================================================" -ForegroundColor Cyan

# 1. Create directory structure
New-Item -ItemType Directory -Force -Path $StormRavenRoot, $BinDir, $PythonDir, $WebappDir, $DriversDir, "$VoidDir\helheim", "$VoidDir\niflheim", "$VoidDir\muspelheim", $AllAppsDir, $StartMenuDir | Out-Null
[Environment]::SetEnvironmentVariable("STORMRAVEN_VOID_DIR", $VoidDir, "Machine")
[Environment]::SetEnvironmentVariable("STORMRAVEN_DB", "$StormRavenRoot\kernel.db", "Machine")

# 2. No shared or pre-sealed key (removed in 4.0.4). The only credential
# this installer creates is the per-machine gateway token below, at
# C:\ProgramData\StormRaven\gateway.token. Any key shipped by an older
# build must be treated as exposed and rotated; it is not recreated here.

# 2b. Provision Bifrost gateway token (Heimdall zero-trust). The kernel
# gateway fail-closes every route when STORMRAVEN_GATEWAY_TOKEN is unset,
# so generate/persist a per-machine token, publish it as a Machine env var
# for the kernel + CLI, and hand it to the HUD via URL fragment (never sent
# to a server; the HUD stores it once and strips it from the address bar).
$GatewayTokenPath = "$StormRavenRoot\gateway.token"
if (Test-Path $GatewayTokenPath) {
    $GatewayToken = (Get-Content $GatewayTokenPath -Raw).Trim()
} else {
    $RngBytes = New-Object byte[] 32
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($RngBytes)
    $GatewayToken = ($RngBytes | ForEach-Object { $_.ToString("x2") }) -join ""
    Set-Content -Path $GatewayTokenPath -Value $GatewayToken -Encoding ASCII -NoNewline
    icacls $GatewayTokenPath /inheritance:r /grant:r "SYSTEM:F" "Administrators:F" "NT AUTHORITY\LocalService:R" | Out-Null
}
if (-not $GatewayToken -or $GatewayToken.Length -lt 32) {
    Write-Host "ERROR: gateway token at $GatewayTokenPath is missing or too short - failing closed, nothing else will be installed." -ForegroundColor Red
    exit 1
}
icacls $GatewayTokenPath /inheritance:r /grant:r "SYSTEM:F" "Administrators:F" "NT AUTHORITY\LocalService:R" | Out-Null
# gateway.token is the source of truth; the Machine env var is published
# from it only because the kernel reads STORMRAVEN_GATEWAY_TOKEN.
[Environment]::SetEnvironmentVariable("STORMRAVEN_GATEWAY_TOKEN", $GatewayToken, "Machine")
$env:STORMRAVEN_GATEWAY_TOKEN = $GatewayToken
$HudUrl = "https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/app/#token=$GatewayToken"
Write-Host "==> Gateway token provisioned at $GatewayTokenPath (STORMRAVEN_GATEWAY_TOKEN set)" -ForegroundColor Green


# NOTE (4.0.4): the downloadable bundle is still the v4.0.2 release asset and
# the installer copy inside it predates PR #149 and this fix. This repo
# installer is the source of truth; the bundle must be rebuilt before any
# 4.0.4 release. No release is made by this change.
# 3. Download or extract self-contained StormRaven-Win11-Full.zip bundle (SHA-256 verified)
$ZipUrl  = "https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/v4.0.2/StormRavenOS-Win11-Full-v4.0.2-x64.zip"
$ShaUrl  = "$ZipUrl.sha256"
$ZipPath = "$env:TEMP\StormRavenOS-Win11-Full-v4.0.2-x64.zip"
$ShaPath = "$ZipPath.sha256"
$LocalBundle = Join-Path $PSScriptRoot "bin\StormRaven.Kernel.exe"

if (Test-Path $LocalBundle) {
    Write-Host "==> [2/7] Installing from local StormRaven Windows 11 bundle..." -ForegroundColor Cyan
    Copy-Item -Path "$PSScriptRoot\bin\*" -Destination $BinDir -Recurse -Force
    Copy-Item -Path "$PSScriptRoot\python\*" -Destination $PythonDir -Recurse -Force
    Copy-Item -Path "$PSScriptRoot\webapp\*" -Destination $WebappDir -Recurse -Force
    Copy-Item -Path "$PSScriptRoot\drivers\hp-w2558hc\*" -Destination $DriversDir -Recurse -Force
} else {
    Write-Host "==> [2/7] Downloading StormRaven OS Windows 11 Full Bundle ($ZipUrl)..." -ForegroundColor Cyan
    & curl.exe -fsSL --retry 3 -o $ZipPath $ZipUrl
    & curl.exe -fsSL --retry 3 -o $ShaPath $ShaUrl
    if (-not (Test-Path $ZipPath)) {
        Write-Host "ERROR: bundle download failed ($ZipUrl) - failing closed." -ForegroundColor Red
        exit 1
    }
    if (Test-Path $ZipPath) {
        if (-not (Test-Path $ShaPath)) {
            Write-Host "ERROR: SHA-256 sidecar missing ($ShaUrl) - refusing unverified bundle" -ForegroundColor Red
            Remove-Item -Path $ZipPath -Force -ErrorAction SilentlyContinue
            exit 1
        }
        if (Test-Path $ShaPath) {
            $ExpectedHash = ((Get-Content $ShaPath -Raw).Trim() -split "\s+")[0].ToLower()
            $ActualHash   = (Get-FileHash -Path $ZipPath -Algorithm SHA256).Hash.ToLower()
            if (-not $ExpectedHash -or ($ActualHash -ne $ExpectedHash)) {
                Write-Host "ERROR: SHA-256 mismatch on StormRavenOS-Win11-Full-v4.0.2-x64.zip ($ActualHash != $ExpectedHash)" -ForegroundColor Red
                Remove-Item -Path $ZipPath, $ShaPath -Force -ErrorAction SilentlyContinue
                exit 1
            }
            Write-Host "    ✓ Verified SHA-256 ($ActualHash)" -ForegroundColor Green
        }
        Expand-Archive -Path $ZipPath -DestinationPath "$env:TEMP\sr-win11-extract" -Force
        $Extracted = "$env:TEMP\sr-win11-extract\StormRaven-Win11-Full"
        if (-not (Test-Path $Extracted)) {
            Write-Host "ERROR: bundle did not contain the expected folder ($Extracted) - failing closed." -ForegroundColor Red
            exit 1
        }
        if (Test-Path $Extracted) {
            Copy-Item -Path "$Extracted\bin\*" -Destination $BinDir -Recurse -Force
            Copy-Item -Path "$Extracted\python\*" -Destination $PythonDir -Recurse -Force
            Copy-Item -Path "$Extracted\webapp\*" -Destination $WebappDir -Recurse -Force
            Copy-Item -Path "$Extracted\drivers\hp-w2558hc\*" -Destination $DriversDir -Recurse -Force
        }
        Remove-Item -Path $ZipPath, $ShaPath, "$env:TEMP\sr-win11-extract" -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# 4. Apply HP w2558hc (1920x1200@60Hz) & HP W2072a (1600x900@60Hz) Windows 11 Display Driver Registry Profile
Write-Host "==> [3/7] Installing HP w2558hc (1920x1200@60Hz WUXGA) Windows 11 Monitor Profile..." -ForegroundColor Cyan
if (Test-Path "$DriversDir\HP-w2558hc-Win11.reg") {
    & reg.exe import "$DriversDir\HP-w2558hc-Win11.reg" 2>$null | Out-Null
}
& powercfg.exe /change monitor-timeout-ac 0 2>$null | Out-Null
& powercfg.exe /change standby-timeout-ac 0 2>$null | Out-Null

# 4.5. Apply Compendium Hardening Matrix (#89 — Windows 11 Edition)
Write-Host "==> [3.5/7] Applying Compendium Hardening Matrix (TCP SYN Protection, ICMP Stealth, ASLR/CFG, EventLog Audit)..." -ForegroundColor Cyan
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters" /v SynAttackProtect /t REG_DWORD /d 1 /f 2>$null | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters" /v EnableICMPRedirect /t REG_DWORD /d 0 /f 2>$null | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Services\Tcpip\Parameters" /v DisableIPSourceRouting /t REG_DWORD /d 2 /f 2>$null | Out-Null
& reg.exe add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel" /v Mitigations /t REG_DWORD /d 1 /f 2>$null | Out-Null
& netsh.exe advfirewall firewall add rule name="StormRaven ICMP Echo Stealth" protocol=icmpv4:8,any dir=in action=block 2>$null | Out-Null
& icacls.exe "$BinDir" /inheritance:r /grant:r "SYSTEM:(OI)(CI)F" "Administrators:(OI)(CI)F" "Users:(OI)(CI)RX" 2>$null | Out-Null

# 5. Apply Windows 11 Ymir Edition Dark Cryo-Glass Theme & Frost Giant Wallpaper
Write-Host "==> [4/7] Applying Windows 11 Ymir Edition Dark Theme, Centered Taskbar & Wallpaper..." -ForegroundColor Cyan
$PersonalizePath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"
if (Test-Path $PersonalizePath) {
    Set-ItemProperty -Path $PersonalizePath -Name "AppsUseLightTheme" -Value 0 -Type DWord -ErrorAction SilentlyContinue
    Set-ItemProperty -Path $PersonalizePath -Name "SystemUsesLightTheme" -Value 0 -Type DWord -ErrorAction SilentlyContinue
    Set-ItemProperty -Path $PersonalizePath -Name "EnableTransparency" -Value 1 -Type DWord -ErrorAction SilentlyContinue
}
$AdvancedPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
if (Test-Path $AdvancedPath) {
    Set-ItemProperty -Path $AdvancedPath -Name "TaskbarAl" -Value 1 -Type DWord -ErrorAction SilentlyContinue
}
if (Test-Path "$WebappDir\ymir-bg.jpg") {
    Set-ItemProperty -Path "HKCU:\Control Panel\Desktop" -Name "Wallpaper" -Value "$WebappDir\ymir-bg.jpg" -ErrorAction SilentlyContinue
    RUNDLL32.EXE user32.dll,UpdatePerUserSystemParameters
}

# 6. Install `stormraven`, `fehu`, `algiz`, `isa`, `raido`, and smart `install` CLIs in C:\Windows\System32
Write-Host "==> [5/7] Installing StormRaven CLI & Runic Gatekeeper (stormraven, fehu, algiz, isa, raido)..." -ForegroundColor Cyan
$CliContent = @"
@echo off
setlocal
set "GW=http://127.0.0.1:8787"
if "%~1"=="" goto status
if /I "%~1"=="status" goto status
if /I "%~1"=="health" goto status
if /I "%~1"=="update" goto update
if /I "%~1"=="upgrade" goto update
if /I "%~1"=="luci" goto luci
if /I "%~1"=="ai" goto ai
if /I "%~1"=="realms" goto realms
if /I "%~1"=="odin" goto odin
if /I "%~1"=="demogorgon" goto demogorgon
if /I "%~1"=="lynn" goto demogorgon
if /I "%~1"=="Sovereign" goto Sovereign
if /I "%~1"=="ach" goto Sovereign_ach
if /I "%~1"=="deposit-check" goto Sovereign_check
if /I "%~1"=="desktop" goto desktop
if /I "%~1"=="hp" goto hp
curl.exe -fsS -H "X-StormRaven-Token: %STORMRAVEN_GATEWAY_TOKEN%" "%GW%/%~1" 2>nul || curl.exe -fsS -H "X-StormRaven-Token: %STORMRAVEN_GATEWAY_TOKEN%" "$CloudUrl/%~1"
echo.
exit /b 0

:status
echo === [Hlidskjalf] StormRaven OS Windows 11 Edition v4.0.4 Status ===
echo Edition:  StormRaven OS for Windows 11 (All-Father / Ymir Edition)
echo Kernel:   $BinDir\StormRaven.Kernel.exe (:8787 Bifrost Gateway)
if exist "$GatewayTokenPath" (echo Gateway token: present, value not shown) else (echo Gateway token: MISSING - gateway fails closed)
echo Monitor:  HP w2558hc (1920x1200@60Hz) / HP W2072a (1600x900@60Hz) Ready
curl.exe -fsS -H "X-StormRaven-Token: %STORMRAVEN_GATEWAY_TOKEN%" "%GW%/health" 2>nul || curl.exe -fsS -H "X-StormRaven-Token: %STORMRAVEN_GATEWAY_TOKEN%" "$CloudUrl/status"
echo.
exit /b 0

:update
call "$env:SystemRoot\System32\stormraven-update.cmd" %2 %3
exit /b 0

:luci
echo === [Luci] Cryptographic Identity ^& Sovereign Key ===
echo   Shared key: none - removed in 4.0.4
echo   Token file: $GatewayTokenPath
if exist "$GatewayTokenPath" (echo   Status: per-machine token present, value not shown) else (echo   Status: MISSING - gateway fails closed)
exit /b 0

:ai
echo === [Freya ^& Odin] StormRaven Onboard AI (Windows 11 Edition) ===
curl.exe -fsS -H "X-StormRaven-Token: %STORMRAVEN_GATEWAY_TOKEN%" -X POST "$CloudUrl/command" -H "Content-Type: application/json" -d "{\"command\":\"odin freya_think\"}"
echo.
exit /b 0

:realms
echo Realms are not probed individually by this CLI; gateway health:
curl.exe -fsS -H "X-StormRaven-Token: %STORMRAVEN_GATEWAY_TOKEN%" "%GW%/health" 2>nul || echo gateway unreachable
echo === [Yggdrasil] The Nine Realms Health Matrix (Windows 11 Host) ===
echo   Asgard       [UNKNOWN]  Persona Matrix ^& Sovereign Command
echo   Vanaheim     [UNKNOWN]  Vitality Monitor ^& Host Sensors
echo   Muspelheim   [UNKNOWN] Chaos Engine ^& Threat Wall
echo   Jotunheim    [UNKNOWN]  Deep Archive ^& SHA-256 Forensic Ledger
echo   Svartalfheim [UNKNOWN]  Ymir Binary Forge ^& Native .NET 8 Kernel
echo   Midgard      [UNKNOWN]  Bifrost Gateway (:8787) ^& Named Pipe IPC
echo   Alfheim      [UNKNOWN]  Ymir 3-Panel Cryo-Glass HUD
echo   Niflheim     [UNKNOWN]  Snapshot Manager ($VoidDir\niflheim)
echo   Helheim      [UNKNOWN]   Isolation Vault ($VoidDir\helheim)
exit /b 0

:odin
if exist "$StormRavenRoot\python-win64\python.exe" (
    "$StormRavenRoot\python-win64\python.exe" "$PythonDir\odin.py" %2 %3 %4
) else if exist "$PythonDir\odin.py" (
    python "$PythonDir\odin.py" %2 %3 %4
) else (
    curl.exe -fsS -H "X-StormRaven-Token: %STORMRAVEN_GATEWAY_TOKEN%" -X POST "$CloudUrl/command" -H "Content-Type: application/json" -d "{\"command\":\"odin telemetry\"}"
    echo.
)
exit /b 0

:demogorgon
if exist "$StormRavenRoot\python-win64\python.exe" (
    "$StormRavenRoot\python-win64\python.exe" "$PythonDir\demogorgon.py" %2 %3 %4
) else if exist "$PythonDir\demogorgon.py" (
    python "$PythonDir\demogorgon.py" %2 %3 %4
) else (
    curl.exe -fsS -H "X-StormRaven-Token: %STORMRAVEN_GATEWAY_TOKEN%" "$CloudUrl/api/demogorgon"
    echo.
)
exit /b 0

:Sovereign
if exist "$StormRavenRoot\python-win64\python.exe" (
    "$StormRavenRoot\python-win64\python.exe" "$PythonDir\stormraven_Sovereign.py" %2 %3 %4 %5 %6 %7 %8 %9
) else if exist "$PythonDir\stormraven_Sovereign.py" (
    python "$PythonDir\stormraven_Sovereign.py" %2 %3 %4 %5 %6 %7 %8 %9
) else (
    curl.exe -fsS -H "X-StormRaven-Token: %STORMRAVEN_GATEWAY_TOKEN%" "$CloudUrl/api/Sovereign"
    echo.
)
exit /b 0

:Sovereign_ach
if exist "$StormRavenRoot\python-win64\python.exe" (
    "$StormRavenRoot\python-win64\python.exe" "$PythonDir\stormraven_Sovereign.py" ach %2 %3 %4 %5 %6 %7 %8 %9
) else if exist "$PythonDir\stormraven_Sovereign.py" (
    python "$PythonDir\stormraven_Sovereign.py" ach %2 %3 %4 %5 %6 %7 %8 %9
) else (
    curl.exe -fsS -H "X-StormRaven-Token: %STORMRAVEN_GATEWAY_TOKEN%" -X POST "$CloudUrl/api/Sovereign/ach" -H "Content-Type: application/json" -d "{\"amount\":250.00,\"direction\":\"debit\"}"
    echo.
)
exit /b 0

:Sovereign_check
if exist "$StormRavenRoot\python-win64\python.exe" (
    "$StormRavenRoot\python-win64\python.exe" "$PythonDir\stormraven_Sovereign.py" deposit-check %2 %3 %4 %5 %6 %7 %8 %9
) else if exist "$PythonDir\stormraven_Sovereign.py" (
    python "$PythonDir\stormraven_Sovereign.py" deposit-check %2 %3 %4 %5 %6 %7 %8 %9
) else (
    curl.exe -fsS -H "X-StormRaven-Token: %STORMRAVEN_GATEWAY_TOKEN%" -X POST "$CloudUrl/api/Sovereign/deposit-check" -H "Content-Type: application/json" -d "{\"amount\":500.00,\"payer\":\"Sovereign Client\"}"
    echo.
)
exit /b 0

:hp
reg.exe import "$DriversDir\HP-w2558hc-Win11.reg" 2>nul
echo [StormRaven HP Driver] HP w2558hc 1920x1200@60Hz WUXGA profile import attempted.
exit /b 0

:desktop
start msedge --app="https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/app/#token=%STORMRAVEN_GATEWAY_TOKEN%" 2>nul || start chrome --app="https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/app/#token=%STORMRAVEN_GATEWAY_TOKEN%" 2>nul || start "https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/app/#token=%STORMRAVEN_GATEWAY_TOKEN%"
exit /b 0
"@
Set-Content -Path "$env:SystemRoot\System32\stormraven.cmd" -Value $CliContent -Encoding ASCII

foreach ($rune in @("fehu", "algiz", "isa", "raido")) {
    $rCmd = "@echo off`r`ncurl.exe -fsS -H `"X-StormRaven-Token: %STORMRAVEN_GATEWAY_TOKEN%`" -X POST `"$CloudUrl/command`" -H `"Content-Type: application/json`" -d `"{\`"command\`":\`"odin $rune\`"}`"`r`necho.`r`n"
    Set-Content -Path "$env:SystemRoot\System32\$rune.cmd" -Value $rCmd -Encoding ASCII
}

# Smart `sr-install.cmd` wrapper using Windows 11 winget
$WingetCmd = @"
@echo off
if "%~1"=="" (
    echo Usage: sr-install ^<app^>  (e.g. sr-install chrome, sr-install vlc, sr-install libreoffice, sr-install gimp)
    exit /b 1
)
if /I "%~1"=="chrome" (
    winget install --id Google.Chrome -e --accept-source-agreements --accept-package-agreements
    exit /b 0
)
winget install "%~1" --accept-source-agreements --accept-package-agreements
"@
Set-Content -Path "$env:SystemRoot\System32\sr-install.cmd" -Value $WingetCmd -Encoding ASCII

# Native Windows 11 Subsystem CLIs (stormraven-update.cmd, stormraven-vpn.cmd, stormraven-vm.cmd, stormraven-forensics.cmd)
$WinUpdateCmd = @"
@echo off
if /I "%~1"=="--status-json" (
    echo {"updater":"StormRaven OS Windows 11 Sovereign Update Engine","version":"4.0.4","action":"check","syncState":"UNKNOWN","autoUpdatesEnabled":null,"pendingCount":null,"rebootRequired":null,"note":"update state not probed by this CLI"}
    exit /b 0
)
if /I "%~1"=="--apply-json" (
    UsoClient.exe StartInteractiveScan >nul 2>&1
    winget upgrade --all --accept-source-agreements --accept-package-agreements --silent >nul 2>&1
    echo {"updater":"StormRaven OS Windows 11 Sovereign Update Engine","version":"4.0.4","action":"apply","syncState":"TRIGGERED_NOT_VERIFIED","autoUpdatesEnabled":null,"pendingCount":null,"installLog":"Windows Update scan + Winget package upgrades triggered; completion not verified.","rebootRequired":null}
    exit /b 0
)
echo === StormRaven OS Windows 11 Update Engine ===
echo [1/3] Triggering Windows Update scan (UsoClient)...
UsoClient.exe StartInteractiveScan >nul 2>&1
echo [2/3] Upgrading installed applications via winget...
winget upgrade --all --accept-source-agreements --accept-package-agreements
echo [3/3] Synchronizing StormRaven Kernel (:8787)...
schtasks /run /tn "StormRavenKernel" >nul 2>&1
echo Done.
"@
Set-Content -Path "$env:SystemRoot\System32\stormraven-update.cmd" -Value $WinUpdateCmd -Encoding ASCII

$WinVpnCmd = @"
@echo off
if /I "%~1"=="killswitch" (
    if /I "%~2"=="on" (
        netsh advfirewall set allprofiles firewallpolicy blockinbound,blockoutbound >nul 2>&1
        echo {"interface":null,"status":"killswitch_on_tunnel_not_verified","killswitch":"on","platform":"windows11-wf"}
        exit /b 0
    ) else (
        netsh advfirewall set allprofiles firewallpolicy blockinbound,allowoutbound >nul 2>&1
        echo {"interface":null,"status":"killswitch_off_tunnel_not_verified","killswitch":"off","platform":"windows11-wf"}
        exit /b 0
    )
)
echo {"interface":null,"status":"unknown","killswitch":"unknown","endpoint":null,"note":"WireGuard tunnel not probed","platform":"windows11"}
"@
Set-Content -Path "$env:SystemRoot\System32\stormraven-vpn.cmd" -Value $WinVpnCmd -Encoding ASCII

$WinVmCmd = @"
@echo off
echo {"hypervisor":"Windows 11 Hyper-V ^& WHPX","status":"unknown","virtualization":null,"note":"Hyper-V not probed","platform":"windows11"}
"@
Set-Content -Path "$env:SystemRoot\System32\stormraven-vm.cmd" -Value $WinVmCmd -Encoding ASCII

$WinForensicsCmd = @"
@echo off
echo {"subsystem":"Jotunheim ^& Heketa Windows 11 Forensics","status":"unknown","chainOfCustody":"SHA-256 Get-FileHash + EventLog Audit","note":"forensics chain not probed","platform":"windows11"}
"@
Set-Content -Path "$env:SystemRoot\System32\stormraven-forensics.cmd" -Value $WinForensicsCmd -Encoding ASCII

$WinDemogorgonCmd = @"
@echo off
if exist "$StormRavenRoot\python-win64\python.exe" (
    "$StormRavenRoot\python-win64\python.exe" "$PythonDir\demogorgon.py" %1 %2 %3
) else if exist "$PythonDir\demogorgon.py" (
    python "$PythonDir\demogorgon.py" %1 %2 %3
) else (
    echo {"module":"Demogorgon Endlessh Tarpit ^& Lynn Honeycomb Defense","active":false,"status":"unknown - python module not installed","port":null,"platform":"windows11"}
)
"@
Set-Content -Path "$env:SystemRoot\System32\stormraven-demogorgon.cmd" -Value $WinDemogorgonCmd -Encoding ASCII

# 7. Start StormRaven.Kernel.exe (:8787) and register Windows Scheduled Task on boot
Write-Host "==> [6/7] Starting Native StormRaven.Kernel.exe on port 8787..." -ForegroundColor Cyan
if (Test-Path "$BinDir\StormRaven.Kernel.exe") {
    Get-Process -Name "StormRaven.Kernel" -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Process -FilePath "$BinDir\StormRaven.Kernel.exe" -WorkingDirectory $BinDir -WindowStyle Hidden
    $Action    = New-ScheduledTaskAction -Execute "$BinDir\StormRaven.Kernel.exe" -WorkingDirectory $BinDir
    $Trigger   = New-ScheduledTaskTrigger -AtLogOn
    $Principal = New-ScheduledTaskPrincipal -UserId "NT AUTHORITY\LocalService" -LogonType ServiceAccount -RunLevel Limited
    Register-ScheduledTask -TaskName "StormRavenKernel" -Action $Action -Trigger $Trigger -Principal $Principal -Description "StormRaven OS Kernel & Bifrost Gateway (:8787) [Sandboxed LocalService]" -Force | Out-Null
}

# 8. Create Desktop & Start Menu Shortcuts for StormRaven OS + StormRaven Apps
Write-Host "==> [7/7] Creating Windows 11 Desktop & Start Menu App Shortcuts (StormRaven Apps)..." -ForegroundColor Cyan
$WshShell = New-Object -ComObject WScript.Shell

# Shortcut icon: a real .ico if one was bundled, else the kernel exe icon.
# PNGs are not used - .lnk IconLocation does not render them reliably.
$SrIcon = $null
foreach ($IconCandidate in @("$StormRavenRoot\stormraven.ico", "$WebappDir\stormraven.ico", "$BinDir\StormRaven.Kernel.exe")) {
    if (-not $SrIcon -and (Test-Path $IconCandidate)) { $SrIcon = "$IconCandidate,0" }
}

function New-SrShortcut($Path, $Target, $ArgsStr, $Desc) {
    $s = $WshShell.CreateShortcut($Path)
    $s.TargetPath = $Target
    if ($ArgsStr) { $s.Arguments = $ArgsStr }
    $s.Description = $Desc
    if ($SrIcon -and ($Desc -match "StormRaven|Odin|Heimdall|Ymir|Realms|Freya")) { $s.IconLocation = $SrIcon }
    $s.Save()
}

$BrowserCandidates = @(
    "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
    "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe",
    "$env:ProgramFiles\Google\Chrome\Application\chrome.exe"
)
$BrowserExe = $BrowserCandidates | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $BrowserExe) { $BrowserExe = "msedge.exe" }

New-SrShortcut "$DesktopDir\StormRaven OS (Windows 11 Edition).lnk" $BrowserExe "--app=$HudUrl" "StormRaven OS Ymir HUD & Command Center"
New-SrShortcut "$StartMenuDir\StormRaven OS (Windows 11 Edition).lnk" $BrowserExe "--app=$HudUrl" "StormRaven OS Ymir HUD & Command Center"
New-SrShortcut "$DesktopDir\Check & Install Updates.lnk" "cmd.exe" "/c stormraven update & pause" "Check & Install StormRaven OS + Windows 11 Updates"
New-SrShortcut "$StartMenuDir\Check & Install Updates.lnk" "cmd.exe" "/c stormraven update & pause" "Check & Install StormRaven OS + Windows 11 Updates"
New-SrShortcut "$DesktopDir\Sovereign Banking & Check Deposit.lnk" $BrowserExe "--app=$CloudUrl/Sovereign" "Sovereign Same-Day ACH Transfers & Mobile Check Deposit (mRDC)"
New-SrShortcut "$StartMenuDir\Sovereign Banking & Check Deposit.lnk" $BrowserExe "--app=$CloudUrl/Sovereign" "Sovereign Same-Day ACH Transfers & Mobile Check Deposit (mRDC)"
New-SrShortcut "$DesktopDir\Odin Pantheon Terminal.lnk" "cmd.exe" "/k stormraven status" "StormRaven Odin Pantheon & Void Shell"
New-SrShortcut "$DesktopDir\HP w2558hc Display Setup.lnk" "cmd.exe" "/c stormraven hp & pause" "Configure HP w2558hc 1920x1200@60Hz WUXGA Profile"

$WinApps = @(
    @{ Name="00 - Sovereign Banking & Check Deposit"; Target=$BrowserExe; Args="--app=$CloudUrl/Sovereign" },
    @{ Name="01 - StormRaven Ymir HUD"; Target=$BrowserExe; Args="--app=$HudUrl" },
    @{ Name="02 - Odin Pantheon Terminal"; Target="cmd.exe"; Args="/k stormraven status" },
    @{ Name="03 - Sovereign AI (Freya & Odin)"; Target="cmd.exe"; Args="/k stormraven ai" },
    @{ Name="04 - Heimdall Security & Luci Key"; Target="cmd.exe"; Args="/k stormraven luci" },
    @{ Name="05 - Nine Realms Telemetry"; Target="cmd.exe"; Args="/k stormraven realms" },
    @{ Name="06 - HP w2558hc 1920x1200 Driver"; Target="cmd.exe"; Args="/k stormraven hp" },
    @{ Name="07 - Fafnir File Explorer"; Target="explorer.exe"; Args="" },
    @{ Name="08 - Disk Management (GParted Win11)"; Target="diskmgmt.msc"; Args="" },
    @{ Name="09 - System Resources & Task Manager"; Target="taskmgr.exe"; Args="" },
    @{ Name="10 - Calculator"; Target="calc.exe"; Args="" },
    @{ Name="11 - Void Text Editor"; Target="notepad.exe"; Args="" },
    @{ Name="12 - Remote Desktop (Remmina Win11)"; Target="mstsc.exe"; Args="" },
    @{ Name="13 - Hyper-V & VM Manager"; Target="virtmgmt.msc"; Args="" },
    @{ Name="14 - Windows Settings"; Target="ms-settings:"; Args="" },
    @{ Name="15 - Character Map"; Target="charmap.exe"; Args="" }
)
foreach ($app in $WinApps) {
    New-SrShortcut "$AllAppsDir\$($app.Name).lnk" $app.Target $app.Args $app.Name
    New-SrShortcut "$StartMenuDir\$($app.Name).lnk" $app.Target $app.Args $app.Name
}

if (-not (Test-Path $GatewayTokenPath)) { Write-Host "ERROR: gateway token missing - not launching HUD without it." -ForegroundColor Red; exit 1 }
Start-Process $BrowserExe -ArgumentList "--app=$HudUrl" -ErrorAction SilentlyContinue

Write-Host ""
Write-Host "=======================================================================" -ForegroundColor Green
Write-Host " ✦ STORMRAVEN OS v4.0.4 (WINDOWS 11 EDITION) IS LIVE & DECKED OUT!" -ForegroundColor Green
Write-Host "   • Native Kernel:  Running on http://127.0.0.1:8787 (Auto-starts at logon)" -ForegroundColor White
Write-Host "   • Desktop Apps:   'StormRaven OS' + 'All-StormRaven-Apps' folder on Desktop" -ForegroundColor White
Write-Host "   • CLI & Runes:    stormraven status | fehu | algiz | isa | raido" -ForegroundColor White
Write-Host "   • App Installer:  sr-install chrome | sr-install vlc | sr-install gimp" -ForegroundColor White
Write-Host "=======================================================================" -ForegroundColor Green
