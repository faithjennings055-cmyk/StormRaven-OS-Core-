# StormRaven OS

**StormRaven OS is a hardened, privacy-focused operating system you can run from a USB stick — built on Ubuntu 26.04 LTS, with a companion Windows 11 edition.**

---

## ⬇️ Download

**Everything is on one page: https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/**

There are exactly three choices. Pick the one that matches your computer.

| | For | Size | Flash Note |
|---|---|---|---|
| **Ubuntu Edition v4.0.3, LIVE ONLY** (`Ubuntu 26.04 · amd64`) | Laptops/desktops 4GB+ RAM; [part00](https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/v4.0.3/StormRavenOS-Ubuntu-26.04-amd64.iso.part00) + [part01](https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/v4.0.3/StormRavenOS-Ubuntu-26.04-amd64.iso.part01) + [.sha256](https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/v4.0.3/StormRavenOS-Ubuntu-26.04-amd64.iso.sha256) | 2,148,798,464 B joined (1,992,294,400 + 156,504,064) | Join parts, verify SHA-256 `3204d2a0b40f91038895b403c39a20e50baf985f69336f3bcf5be41d3921463d`, then Rufus/balenaEtcher/`dd`. Internal branding still v3.9.0 |
| **Windows bundle v4.0.2** (`Windows 10/11 · x64`) | PCs already running Windows | 35,090,130 bytes | Zip bundle, not a bootable ISO; no boot-verified Windows ISO exists yet |
| **Tiny Edition** | Held — shipped 469 MB ISO kernel-panicked in UEFI+BIOS VM tests (2026-12-16); a distinct 1.17 GB Tiny now builds in CI (570 vs 1,293 packages) but is **not published** until install proof passes | — | Not offered yet |

## 💾 Put it on a USB stick

You need one empty USB stick, 8GB or bigger. **Everything on the stick will be erased.**

1. **Windows** — install [Rufus](https://rufus.ie), open it, choose your stick, click **SELECT** and pick the downloaded file, click **START**.
2. **Mac** — install [balenaEtcher](https://etcher.balena.io), click **Flash from file**, pick the downloaded file and your stick, click **Flash**.
3. **Linux (Ubuntu ISO only)** — `lsblk` to find your stick, then `sudo dd if=THE-FILE.iso of=/dev/sdX bs=4M status=progress` *(the Windows download is a zip bundle, not an ISO — never `dd` it)*.
4. **Boot it** — restart with the stick plugged in and tap the boot-menu key as it powers on: **F12**, **F9** or **Esc** on most PCs, or **hold Volume-Down** on a Surface. Choose the USB stick by name.

**LIVE ONLY — do not use the in-ISO installer.** Install-to-disk testing (2026-12-20) found it broken and dangerous: missing whiptail, mkfs.vfat, GRUB and kernel pieces, it can erase a disk and still claim success. Boot the live session only.

## ✅ Verify your download

Every release has a `.sha256` file next to it. Compare it before you flash:

```bash
sha256sum StormRavenOS-*.iso                   # Linux / Mac
certutil -hashfile StormRavenOS-*.iso SHA256   # Windows
```

The output must match the checksum shown on the download page exactly.

## 🔐 What's inside

- **WireGuard VPN** built in, with a kill switch
- **Virtual machines** — KVM/QEMU and virt-manager preinstalled
- **Forensic tools** for disk and memory acquisition, with chain-of-custody hashing
- **Full desktop** — browser, office suite, terminal, file manager, media player
- **Local health service** on `http://localhost:8787/health`

## 🗺️ Repository map

Source version is in [`VERSION`](VERSION) (currently **4.0.4, unreleased** —
install proof pending; the published downloads above are v4.0.3 live-only and
the v4.0.2 Windows bundle).

| Path | What lives there |
|---|---|
| [`distro/`](distro/README.md) | ISO builders (Ubuntu + Tiny), live-build config, Windows editions, installer scripts (`.sh` + PowerShell pairs with `.sha256` sidecars) |
| [`docs/`](docs/README.md) | GitHub Pages site (`index.html` = download page), Ymir shell, beta, netboot, profiles, design notes |
| Root `*.cs`, `Kernel/`, `Core/`, `Contracts/`, `Ipc/`, `Storage/`, `Providers/`, `ContextBus/` | StormRaven.Kernel (.NET) — gateway/kernel service |
| `StormRaven.Python/` | Python Pantheon modules (Odin, Heimdall, Thor, Loki, Freya, …) |
| [`agents/`](agents/README.md) | Zulu + nine realm tech-support agents |
| [`ios/`](ios/StormRavenCompanion/README.md) | StormRavenCompanion iOS app (SwiftUI) |
| [`mobile/`](mobile/ARCHITECTURE.md) | Mobile Link + Full architecture (design) |
| `app/`, `webapp/` | PWA / Ymir HUD web front ends |
| `installers/` | Windows deployment pipeline scripts |
| `tests/` | Python test suite run by CI |
| `.github/workflows/` | CI, ISO builds, release publishing |
| `archive/`, `releases/` | Historical material — not current downloads; see `archive/README.md` |

## 📚 More

- [Documentation index](docs/README.md)
- [Architecture & design notes](docs/StormRaven_OS_Blueprint.md)
- [Building the ISOs from source](distro/README.md)
- [Contributing & repo structure](CONTRIBUTING.md)
- [Security & vulnerability reporting](SECURITY.md)
- [License & copyright](TERMS_AND_COPYRIGHT.md)
