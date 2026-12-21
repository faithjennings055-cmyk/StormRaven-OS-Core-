# StormRaven OS — Windows 10 and Windows 11 (4.0.4 source)

Both editions live here, in `distro/windows11/` (the folder name is historical):

| Edition | Installer | Unattended file | ISO builder |
|---|---|---|---|
| **Windows 11** | `Install-StormRaven-Win11.ps1` | `autounattend.xml` | `Build-StormRaven-Win11-ISO.ps1` |
| **Windows 10 x64 / Surface** | `Install-StormRaven-Win10.ps1` | `autounattend-win10-surface.xml` | `Build-StormRaven-Win10-Surface-ISO.ps1` |

> **Status, plainly:** 4.0.4 is fixed *source*. It is **not tested on real
> Windows hardware**, no 4.0.4 bundle or ISO has been released, and the
> downloadable bundle the installers fetch is still the **v4.0.2** release
> asset — the installer copy inside that zip predates PR #149 and this fix.
> The repo installers in this folder are the source of truth; the bundle must
> be rebuilt (rebundled) and boot/install-tested before any 4.0.4 release.
> The Windows ISOs are experimental, need your own licensed Microsoft base
> ISO and ADK, and have never been boot-tested.

## Install (Administrator PowerShell)

`curl.exe`, not `Invoke-WebRequest`: old Windows 10 / Surface 3 PowerShell
TLS fails against GitHub, while the in-box `curl.exe` (Windows 10 1803+) works.
Download, verify SHA-256 fail-closed, then run — Windows 11:

```powershell
curl.exe -fsSL --retry 3 -o Install-StormRaven-Win11.ps1 https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/distro/windows11/Install-StormRaven-Win11.ps1
curl.exe -fsSL --retry 3 -o Install-StormRaven-Win11.ps1.sha256 https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/distro/windows11/Install-StormRaven-Win11.ps1.sha256
$exp=((Get-Content .\Install-StormRaven-Win11.ps1.sha256 -Raw).Trim() -split "\s+")[0].ToLower()
if ((Get-FileHash .\Install-StormRaven-Win11.ps1 -Algorithm SHA256).Hash.ToLower() -eq $exp) { powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-StormRaven-Win11.ps1 } else { throw "SHA-256 mismatch" }
```

Windows 10 / Surface: same four lines with `Install-StormRaven-Win10.ps1`.
From a local clone or zip extract, just run the file in this folder — no
download of the installer itself.

## Credentials (changed in 4.0.4)

- **No shared, pre-sealed, or hardcoded key.** The shared key the Windows 11
  installer used to write, and the plaintext copy that used to be in this
  README, are removed. Because they were published, that key must be treated
  as **exposed and rotated** wherever it was ever trusted; deleting it from
  HEAD does not remove it from git history or old release bundles.
- The only credential an installer creates is a **per-machine gateway token**
  (32 random bytes) at `C:\ProgramData\StormRaven\gateway.token`, ACL'd to
  SYSTEM / Administrators / LocalService-read. That file is the source of
  truth; `STORMRAVEN_GATEWAY_TOKEN` (Machine) is published from it only
  because the kernel reads the environment variable. If the token is missing
  or too short the installer **fails closed** and does not launch the HUD.
- The CLI never prints the token (`stormraven luci` reports present/missing).
- Known limit: a Machine environment variable and the HUD shortcut's
  `#token=` fragment are readable by other local users on a shared machine.
  Fixing that properly needs the kernel to read `gateway.token` directly and
  a launcher that injects the token at click time — follow-up, not done here.

## What it installs

1. Native C# kernel + Bifrost gateway on `127.0.0.1:8787` (loopback, token
   required), scheduled task at logon, vaults under
   `C:\ProgramData\StormRaven\void`.
2. `stormraven` CLI plus rune commands in `C:\Windows\System32`.
   Status output is honest: realms, VPN, VM, forensics and update state the
   CLI does not probe report `UNKNOWN` / `null`, not a fabricated ONLINE.
3. Ymir dark theme, desktop and Start Menu shortcuts. StormRaven shortcuts
   get an icon from a bundled `stormraven.ico` if present, else the kernel
   exe icon (`.lnk` files do not render PNGs reliably, so no PNG icon).
4. Windows 10 edition: Surface touch/pen/rotation profile, x64 gate, and the
   first-run HUD now launches **with** the provisioned token (it previously
   opened the gateway URL without one).

## Unattended ISO

Drop the matching unattend file (renamed `autounattend.xml`) in the root of
your own licensed Windows ISO/USB, or use the builders above, which stage the
right file — the Windows 10 builder previously staged the Windows 11 file.
You set your own account credentials in OOBE (none are hardcoded). First
logon prefers the offline installer in `C:\ProgramData\StormRaven\`,
otherwise downloads it with `curl.exe`; either way SHA-256 is verified
before it runs, and a mismatch exits without installing.

PowerShell coverage of every shell script, with honest exceptions:
[`../POWERSHELL.md`](../POWERSHELL.md).
