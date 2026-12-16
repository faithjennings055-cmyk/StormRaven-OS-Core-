#Requires -Version 5.1
<#
.SYNOPSIS
  PowerShell version of distro/live-build/config/includes.chroot/usr/local/bin/install-win11-hp.sh (StormRaven OS Core).
.DESCRIPTION
  Downloads the canonical shell script and its .sha256 sidecar from GitHub,
  verifies SHA-256, then runs it under WSL2 bash (the script's native
  environment). Fails closed on checksum mismatch or missing WSL.
  Pass-through arguments are forwarded to the shell script.
#>
[CmdletBinding()]
param([Parameter(ValueFromRemainingArguments=$true)][string[]]$ScriptArgs)
$ErrorActionPreference = 'Stop'
$RawBase = 'https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main'
$RelPath = 'distro/live-build/config/includes.chroot/usr/local/bin/install-win11-hp.sh'
$WorkDir = Join-Path $env:TEMP 'stormraven-scripts'
New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
$Script = Join-Path $WorkDir 'install-win11-hp.sh'
Invoke-WebRequest "$RawBase/$RelPath" -OutFile $Script
Invoke-WebRequest "$RawBase/$RelPath.sha256" -OutFile "$Script.sha256"
$Expected = ((Get-Content "$Script.sha256" -Raw) -split '\s+')[0].ToLower()
$Actual = (Get-FileHash $Script -Algorithm SHA256).Hash.ToLower()
if ($Actual -ne $Expected) { throw "SHA-256 mismatch for install-win11-hp.sh: expected $Expected got $Actual" }
Write-Host "Verified install-win11-hp.sh (SHA-256 OK)"
if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
  throw 'WSL2 not found. Install it with: wsl --install -d Ubuntu, reboot, then re-run.'
}
$WslPath = (wsl.exe wslpath -a ($Script -replace '\\','/')).Trim()
& wsl.exe bash $WslPath @ScriptArgs
exit $LASTEXITCODE
