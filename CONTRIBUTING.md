# Contributing to StormRaven OS

StormRaven is one word. Preserve the Norse module/realm terminology.

## Where things go

See the repository map in [README.md](README.md) and the
[documentation index](docs/README.md). In short:

- ISO/distro work → `distro/` (builder scripts at its root, live-build
  config under `distro/live-build/`, Windows under `distro/windows11/`)
- Public web pages → `docs/` (GitHub Pages root; `docs/index.html` is the
  download page). Root `index.html`/`download.html` are older copies —
  update `docs/index.html` first and keep warnings in sync.
- Kernel/gateway → root C# project + `Kernel/`, `Core/`, `Contracts/`,
  `Ipc/`, `Storage/`, `Providers/`, `ContextBus/`
- Python Pantheon → `StormRaven.Python/`
- Agents → `agents/`; iOS → `ios/`; mobile design → `mobile/`
- Tests → `tests/`; CI → `.github/workflows/`
- Historical material → `archive/` (do not add current downloads there;
  release artifacts belong on GitHub Releases, not in git)

## Change rules

1. **Version honesty.** `VERSION` is the source version. Do not claim a
   release, install, or download works until it is proven (VM live boot +
   blank-disk install + boot without ISO for install claims). The v4.0.3
   LIVE ONLY warning stays until a fixed install is proven and published.
2. **Script pairs + sidecars.** Installer/builder scripts ship as `.sh` and
   PowerShell pairs where applicable, each with a regenerated `.sha256`
   sidecar in the same commit. PowerShell files need a UTF-8 BOM.
3. **Parse-check, don't execute installers** on a dev machine to "test"
   them. Syntax-check scripts; proof happens in CI/VM.
4. **No secrets, ever.** No keys, tokens, certificates, or signing material
   in commits. Anything exposed is treated as burned and rotated by the
   owner; never reuse exposed signing material.
5. **No new binaries in git.** ISOs, IPAs, DEBs, and tarballs go to GitHub
   Releases. (`.gitignore` already says so; tracked legacy binaries are
   historical and are removed only deliberately.)
6. **Fail closed.** Auth, installer target selection, and destructive
   operations refuse on missing/ambiguous input. Tests assert refusal;
   never weaken a guard to make a test pass.
7. **CI green before merge.** `build-linux` must pass. Workers/Cloudflare
   auth failures are external and noted as such, not "fixed" in-repo.
