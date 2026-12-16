---
name: StormRaven v3.9.0 32-bit & iOS
description: Deliverables and status for the 32-bit and iOS signed releases (verified 2026-11-12)
---

# 32-bit x86 (i386/i686) Release
The 32-bit version was delivered on 2026-11-12 to meet urgent requirements for legacy hardware and iSH.

**Deliverables**:
- **Bootable ISO**: [StormRavenOS-v3.9.0-i386.iso](https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/)
- **Debian Package**: [stormraven-os-3.9.0-i386.deb](https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/)
- **Download Hub**: [faithjennings055-cmyk.github.io/StormRaven-OS-Core-/32bit](https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/)

# iOS Signed Installation
Delivered via Cloud Mac / GitHub Actions build pipeline on 2026-11-12.

**Deliverables**:
- **Signed .ipa**: [StormRavenOS.ipa](https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/)
- **Signed Profile**: [StormRaven-Signed-iOS.mobileconfig](https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/)
- **iOS Hub**: [faithjennings055-cmyk.github.io/StormRaven-OS-Core-/ipa](https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/)

**Technical Path**:
- Compiled using macOS-15 runners via GitHub Actions.
- Signed using an Apple Developer / Enterprise certificate.
- Deployable via sideloading or direct profile installation.
