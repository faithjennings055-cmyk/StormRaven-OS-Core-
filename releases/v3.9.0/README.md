# StormRaven OS v3.9.0 — historical scripts

The binaries that used to live in this folder were untracked on
2026-12-22. Verified copies (identical size and SHA-256) are assets on
the `builds-latest` release:
https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/tag/builds-latest

| File | Bytes | SHA-256 |
|---|---:|---|
| `StormRavenOS.ipa` | 266,233 | `64b4816d4943bc7ee2d67d169823ce78fa060b4dbbb725a869868e1a0058e373` |
| `stormraven-os-3.9.0-i386-32bit.tar.gz` | 10,191,285 | `4976f758629a09f78f58a53789922bcc6190cc58a335afd91005da92445f35ae` |
| `stormraven-os_3.9.0_amd64.deb` | 664,068 | `dc41de636fb75d6ee4e30f188c33172642f63b6134b65351e71ecc0c587f44ca` |
| `stormraven-os_3.9.0_i386.deb` | 9,653,976 | `937f136803cd8f71f24d942fa7583576a1dfe72a25a35579b09f1d2b6a5ad578` |

The table above is the in-repo hash record (sidecars were removed
with the binaries; the repo sidecar test requires artifacts present). The
duplicate `profiles/` copies were removed; canonical Apple profiles
live in [`../../docs/profiles/`](../../docs/profiles/) (Pages-served).
Scripts in this folder are historical — current installers are in
`distro/`. Nothing here is a current download.
