# PowerShell coverage (4.0.4)

Inventory of every `.sh` in the repo against a `.ps1` counterpart.
56 shell scripts, 42 paired after this change, 14 documented
exceptions. Quality over quantity: no fake counterparts.

## The one template (PowerShell 5.1)

Current install/setup/build/upgrade wrappers (PR #139, reworked in 4.0.4)
all follow one pattern:

1. **Local-first** — if the `.sh` sits next to the `.ps1` (`$PSScriptRoot`, a
   clone or zip extract), that copy is used; no network.
2. **Otherwise `curl.exe`** downloads the script and its `.sha256` sidecar.
   Not `Invoke-WebRequest`: old Windows 10 / Surface 3 PowerShell TLS fails
   against GitHub.
3. **SHA-256 verified fail-closed** on every download; a missing sidecar or
   mismatch refuses to run.
4. Runs under **WSL2 bash**. These are wrappers, **not native Windows ports**;
   a script that needs Linux devices (USB flashing, ISO building) still needs
   them visible to WSL2, and that is untested per script.

`setup-devbox.ps1` (agents/zulu/imported/webserver/static/) is the one genuine
gap filled in 4.0.4. Missing `.sh.sha256` sidecars were added for
`apply-stormraven-gnome.sh`, `distro/scripts/setup-ssh.sh` and
`asc-sign-ship.sh`, without which their wrappers could never verify a download.

Native Windows PowerShell (no WSL) is `distro/windows11/` and `installers/`,
plus the Surface/SD writers in `distro/`.

## Not reworked, on purpose

- `releases/v3.9.0/*.ps1` — historical release snapshot, still the old
  Invoke-WebRequest template and old installers. Do not install from there.
- `distro/live-build/.../includes.chroot/**/*.ps1` — in-ISO Linux tools.
  PowerShell does not run in the chroot; the existing copies are inert and no
  new chroot `.ps1` should be added.

## Exceptions — no .ps1, and why

| Script | Why |
|---|---|
| `agents/zulu/imported/distro/ci/verify-surface-boot.sh` | CI check, imported agent tree |
| `agents/zulu/imported/ready.sh` | Linux service readiness, imported agent tree |
| `agents/zulu/imported/start.sh` | Linux service start, imported agent tree |
| `agents/zulu/imported/webserver.sh` | Linux webserver launcher, imported agent tree |
| `archive/StormRaven.Installer/restore_odin.sh` | archive, Linux restore |
| `archive/StormRavenOS/StormRaven.Installer/restore_odin.sh` | archive duplicate, Linux restore |
| `archive/ios/StormRavenCompanion/scripts/cloud-build-and-sign.sh` | archive, iOS/macOS signing |
| `distro/ci/export-all-builds.sh` | CI (GitHub Actions Linux runner) |
| `distro/ci/hygiene-gate.sh` | CI gate |
| `distro/ci/validate-asc-key.sh` | CI, App Store Connect secret validation |
| `distro/ci/verify-asc-credentials.sh` | CI, App Store Connect secret validation |
| `distro/ci/verify-iso-gate.sh` | CI gate |
| `distro/live-build/config/includes.chroot/etc/profile.d/99-stormraven-ephemeral-history.sh` | in-ISO Linux profile.d; a chroot .ps1 would never run |
| `ios/StormRavenCompanion/scripts/cloud-build-and-sign.sh` | iOS/macOS signing (Xcode toolchain) |

## Paired

- `agents/zulu/imported/webserver/static/setup-devbox.sh` + `.ps1`
- `distro/build-ubuntu-iso.sh` + `.ps1`
- `distro/build-win11-iso.sh` + `.ps1`
- `distro/flash-usb.sh` + `.ps1`
- `distro/genesis-v3.9.sh` + `.ps1`
- `distro/gnome/scripts/apply-stormraven-gnome.sh` + `.ps1`
- `distro/install-chromebook.sh` + `.ps1`
- `distro/install-full.sh` + `.ps1`
- `distro/live-build/config/includes.chroot/usr/local/bin/install-win11-hp.sh` + `.ps1`
- `distro/live-build/config/includes.chroot/usr/local/bin/install-win11.sh` + `.ps1`
- `distro/live-build/config/includes.chroot/usr/local/bin/make-ventoy-usb.sh` + `.ps1`
- `distro/live-build/config/includes.chroot/usr/local/bin/vm-win11.sh` + `.ps1`
- `distro/make-surface3-usb.sh` + `.ps1`
- `distro/make-ventoy-usb.sh` + `.ps1`
- `distro/make-win10-surface-usb.sh` + `.ps1`
- `distro/make-win11-usb.sh` + `.ps1`
- `distro/mobile/install-ubuntu-mobile.sh` + `.ps1`
- `distro/repack-ubuntu-iso.sh` + `.ps1`
- `distro/scripts/install-mobile.sh` + `.ps1`
- `distro/scripts/setup-all.sh` + `.ps1`
- `distro/scripts/setup-ssh.sh` + `.ps1`
- `distro/scripts/upgrade-void.sh` + `.ps1`
- `distro/signing/asc-sign-ship.sh` + `.ps1`
- `distro/signing/make-p12.sh` + `.ps1`
- `distro/upgrade-hp.sh` + `.ps1`
- `distro/upgrade-live.sh` + `.ps1`
- `distro/upgrade-void.sh` + `.ps1`
- `installers/setup-realms.sh` + `.ps1`
- `releases/v3.9.0/flash-usb.sh` + `.ps1`
- `releases/v3.9.0/install-32bit.sh` + `.ps1`
- `releases/v3.9.0/install-chromebook.sh` + `.ps1`
- `releases/v3.9.0/install-ios.sh` + `.ps1`
- `releases/v3.9.0/install-win11.sh` + `.ps1`
- `releases/v3.9.0/make-surface3-usb.sh` + `.ps1`
- `releases/v3.9.0/make-ventoy-usb.sh` + `.ps1`
- `releases/v3.9.0/make-win10-surface-usb.sh` + `.ps1`
- `releases/v3.9.0/make-win11-usb.sh` + `.ps1`
- `releases/v3.9.0/setup-all.sh` + `.ps1`
- `releases/v3.9.0/setup-devbox.sh` + `.ps1`
- `releases/v3.9.0/setup-ssh-ubuntu.sh` + `.ps1`
- `releases/v3.9.0/setup-ssh.sh` + `.ps1`
- `releases/v3.9.0/upgrade-hp.sh` + `.ps1`

## Verification limit

Edited and syntax-checked statically only; **no script was executed**, and
none of this is tested on real Windows yet. First real test should be a
throwaway VM or the Surface 3, installer first, then one wrapper local-first
and one wrapper by download.
