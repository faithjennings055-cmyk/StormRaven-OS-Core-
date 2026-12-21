# StormRaven OS — Hosts (GitHub only)

| Host | URL | Serves |
|---|---|---|
| GitHub Pages | https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/ | Download page, web shell (`app/`), beta (`beta/`), Apple profiles (`profiles/`) |
| Releases: Ubuntu v4.0.3 (Latest, LIVE ONLY) | https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/tag/v4.0.3 | Ubuntu ISO parts (1,992,294,400 + 156,504,064 B), .sha256, SHA256SUMS.txt; in-ISO installer broken/dangerous, do not install to disk |
| Releases: artifacts | https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/tag/v3.9.0-artifacts | APK/IPA, Tiny + Ubuntu ISOs, profiles, Surface3-EFI-Boot-Kit.zip, asc tooling |
| Releases: builds | https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/tag/builds-latest | Rolling ISO parts + join scripts, APK/IPA |
| Releases: scripts | https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/tag/scripts-current | Install scripts + verified .sha256 sidecars (immutable pinned tags) |
| Raw | https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/<path> | Any repo file: installers, freya-cli.py, stormraven-core32, autounattend XML |
| Local gateway | http://127.0.0.1:8787 | Dynamic services: command API, terminal, MDM enrollment target, tech-support routing |

Rules: download-then-verify SHA-256-then-run; never pipe-to-shell.
Windows 11 ISO: 4-part Ymir assets exist on v3.9.0-artifacts
(7,252,258,816 bytes total, SHA-256 sidecar present) but boot/install were
never verified; do not offer them as a working installer. Current Windows
download is the v4.0.2 zip bundle (35,090,130 bytes).
Tiny: shipped 469,303,296-byte ISO kernel-panicked in UEFI+BIOS VM tests
(2026-12-16); do not link it as working. Netboot: no single-file verified
ISO exists (Ubuntu ships as split parts), so the iPXE menu offers no ISO boot.
There is no sale/store page, price, or checkout link in this repo or on Pages;
beta access is manual review via docs/beta/ only.
Dynamic/remote MDM has no GitHub equivalent: profiles are static-hosted on
Pages, enrollment/control stays on the local gateway.
