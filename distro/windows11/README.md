# StormRaven OS — Windows 11 Edition (`distro/windows11/`, Issues #63 & #80)

Brings the full **StormRaven OS: Infinity Protocol** experience to Windows 11 with strict SHA-256 supply-chain verification (no blind `irm | iex` piping and no plaintext credentials in `autounattend.xml`).

## Option 1: SHA-256 Verified Windows 11 Installer (Recommended)
Run in an Administrator PowerShell window on any Windows 11 PC or VM:
```powershell
$u = "https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/releases/v3.9.0"
Invoke-WebRequest "$u/install-win11.ps1" -OutFile install-win11.ps1
Invoke-WebRequest "$u/install-win11.ps1.sha256" -OutFile install-win11.ps1.sha256
if ((Get-FileHash .\install-win11.ps1 -Algorithm SHA256).Hash.ToLower() -ne (Get-Content .\install-win11.ps1.sha256).Split()[0].ToLower()) { throw "SHA-256 mismatch!" }
.\install-win11.ps1
```
Or from a local clone of `StormRaven-OS-Core-`:
```powershell
powershell -ExecutionPolicy Bypass -File .\distro\windows11\Install-StormRaven-Win11.ps1
```

### What it installs on Windows 11
1. **Native C# Kernel & Bifrost Gateway (`:8787` + Named Pipe IPC):** Builds and starts `StormRaven.Kernel.exe` with Helheim, Niflheim, and Muspelheim vaults under `C:\ProgramData\StormRaven\void`.
2. **Pre-sealed Luci Key:** Provisions `C:\ProgramData\StormRaven\Luci.key` (`SR-LUCI-INFINITY-WIN11-SOVEREIGN-KEY-v3.4`).
3. **`stormraven` CLI (`C:\Windows\System32\stormraven.cmd`):**
   - `stormraven status`
   - `stormraven realms`
   - `stormraven ai`
   - `stormraven luci`
   - `stormraven odin`
   - `stormraven desktop`
4. **Ethereal Void Windows 11 Theme:** Enables system/app dark mode, `#07030a` deep void background, centered Windows 11 taskbar, and creates the **StormRaven OS** desktop launcher.

## Option 2: Custom Windows 11 ISO (`autounattend.xml`)
Drop `distro/windows11/autounattend.xml` into the root of any Windows 11 23H2/24H2 ISO (or USB stick). You set your own local administrator account credentials interactively during Windows OOBE (no hardcoded plaintext password), and on first logon Windows verifies the SHA-256 checksum of `install-win11.ps1` before bootstrapping the StormRaven OS stack.
