#Requires -Version 5.1
<#
.SYNOPSIS
  PowerShell version of distro/gnome/scripts/apply-stormraven-gnome.sh (StormRaven OS Core, 4.0.4 template).
.DESCRIPTION
  Local-first: if apply-stormraven-gnome.sh sits next to this script ($PSScriptRoot, a clone or
  zip extract), that copy runs under WSL2 bash - no network needed.
  Otherwise the canonical script and its .sha256 sidecar are downloaded with
  curl.exe (not Invoke-WebRequest: old Windows 10 / Surface 3 PowerShell TLS
  fails against GitHub) and SHA-256 is verified fail-closed before running.
  This is a WSL2 wrapper, not a native Windows port of the shell script.
  Pass-through arguments are forwarded to the shell script.
#>
[CmdletBinding()]
param([Parameter(ValueFromRemainingArguments=$true)][string[]]$ScriptArgs)
$ErrorActionPreference = 'Stop'
$RawBase = 'https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main'
$RelPath = 'distro/gnome/scripts/apply-stormraven-gnome.sh'
$LocalScript = if ($PSScriptRoot) { Join-Path $PSScriptRoot 'apply-stormraven-gnome.sh' } else { $null }
if ($LocalScript -and (Test-Path $LocalScript)) {
  $Script = $LocalScript
  Write-Host "Using local apply-stormraven-gnome.sh next to this script (no download)."
} else {
  if (-not (Get-Command curl.exe -ErrorAction SilentlyContinue)) {
    throw 'curl.exe not found (Windows 10 1803+ ships it). Update Windows or run this from a local clone.'
  }
  $WorkDir = Join-Path $env:TEMP 'stormraven-scripts'
  New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
  $Script = Join-Path $WorkDir 'apply-stormraven-gnome.sh'
  & curl.exe -fsSL --retry 3 -o $Script "$RawBase/$RelPath"
  if ($LASTEXITCODE -ne 0) { throw "Download failed: $RawBase/$RelPath" }
  & curl.exe -fsSL --retry 3 -o "$Script.sha256" "$RawBase/$RelPath.sha256"
  if ($LASTEXITCODE -ne 0) { throw "SHA-256 sidecar download failed for apply-stormraven-gnome.sh - refusing unverified script." }
  $Expected = ((Get-Content "$Script.sha256" -Raw).Trim() -split '\s+')[0].ToLower()
  $Actual = (Get-FileHash $Script -Algorithm SHA256).Hash.ToLower()
  if (-not $Expected -or ($Actual -ne $Expected)) { throw "SHA-256 mismatch for apply-stormraven-gnome.sh: expected $Expected got $Actual" }
  Write-Host "Verified apply-stormraven-gnome.sh (SHA-256 OK)"
}
if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
  throw 'WSL2 not found. Install it with: wsl --install -d Ubuntu, reboot, then re-run.'
}
$WslPath = (wsl.exe wslpath -a ($Script -replace '\\','/')).Trim()
if ($ScriptArgs) { & wsl.exe bash $WslPath @ScriptArgs } else { & wsl.exe bash $WslPath }
exit $LASTEXITCODE
