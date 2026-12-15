# StormRaven OS — Hosts (GitHub only)

| Host | URL | Serves |
|---|---|---|
| GitHub Pages | https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/ | Download page, web shell (`app/`), beta (`beta/`), Apple profiles (`profiles/`) |
| Releases: artifacts | https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/tag/v3.9.0-artifacts | APK/IPA, Tiny + Ubuntu ISOs, profiles, Surface3-EFI-Boot-Kit.zip, asc tooling |
| Releases: builds | .../releases/download/builds-latest/ | Rolling ISO parts + join scripts, APK/IPA |
| Releases: scripts | .../releases/download/scripts-current/ | Install scripts + verified .sha256 sidecars (immutable pinned tags) |
| Raw | https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/<path> | Any repo file: installers, freya-cli.py, stormraven-core32, autounattend XML |
| Local gateway | http://127.0.0.1:8787 | Dynamic services: command API, terminal, MDM enrollment target, tech-support routing |

Rules: download-then-verify SHA-256-then-run; never pipe-to-shell.
Windows 11 ISO: no verified build exists on any host yet (release notes);
do not link parts until a real build is published and hashed.
Dynamic/remote MDM has no GitHub equivalent: profiles are static-hosted on
Pages, enrollment/control stays on the local gateway.
