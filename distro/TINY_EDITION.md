# StormRaven Tiny — why it was 2 GB, and what Tiny now is

## Root cause (verified in source, 2026-12-20)

Tiny was never a distinct edition. `.github/workflows/build-isos.yml` ran:

```
sudo bash distro/build-ubuntu-iso.sh --tiny || sudo TINY=1 bash distro/build-ubuntu-iso.sh
```

but `distro/build-ubuntu-iso.sh` ignored **both** `--tiny` and `TINY` (zero
references in the script). Every Tiny build was a second full Ubuntu build:
same packages, same desktop, same default output name
(`StormRavenOS-Ubuntu-26.04-amd64.iso`), ~2.14 GB in run #4 — which is why the
2026-12-17 VM trial found an Ubuntu-named ISO at Ubuntu size booting the same
desktop. Locally it was worse: both editions shared
`/var/tmp/stormraven-ubuntu-build`, so Tiny could silently reuse a cached
full-edition chroot.

The full ISO's bulk, in rough order: `ubuntu-desktop-minimal` GNOME +
extensions/tweaks/Yaru/fonts, Google Chrome, Falkon (QtWebEngine),
QEMU/libvirt/virt-manager/OVMF, the forensic suite (sleuthkit, binwalk,
yara, exiftool, …), CUPS/SANE/ffmpeg/PipeWire/Timeshift/lightdm, plus kept
apt lists, docs and all locales. Compression was never the problem — the
squashfs already used `-comp xz -b 1M`.

Note what actually boots: the 2026-12-17 screenshots show the Openbox
Ethereal Void wallpaper + xterm, i.e. the tty1-autologin session, not GNOME.
Tiny keeps exactly that verified path.

## What Tiny is now

`--tiny` and `TINY=1` are honoured. Tiny gets its own work dir
(`/var/tmp/stormraven-tiny-build`) and ISO name
(`StormRavenOS-Tiny-26.04-amd64.iso`); explicit `WORK_DIR`/`OUTPUT_ISO`
still win. The full edition's package path is unchanged.

Kept: Ubuntu kernel + casper + systemd, StormRaven.Kernel, local gateway,
Python Pantheon, webapp static export, Ethereal Void (Xorg/Openbox/xterm/feh),
Ymir HUD, WireGuard + ufw, NetworkManager + wpasupplicant, bluez, SSH,
unattended-upgrades, and the disk installer with its tools
(parted, dosfstools, e2fsprogs, efibootmgr, grub-pc/efi binaries, whiptail).

Named explicitly because they were previously only transitive deps of
GNOME/virt-manager — dropping GNOME without them would break the desktop:
`python3-gi` + `gir1.2-gtk-3.0` (the GTK 3 HUD, `stormraven-shell-window`),
`dbus-x11`, `fonts-dejavu-core`, `wpasupplicant`.

Dropped: GNOME/gdm3/lightdm (no display manager; tty1 autologin starts
Xorg/Openbox directly), Chrome, Falkon, QEMU/libvirt/virt-manager/OVMF,
forensic suite, CUPS, SANE, PipeWire/WirePlumber, ffmpeg, Timeshift,
p7zip-full. No browser ships in Tiny — the HUD is native GTK, and a browser
is one online `apt-get install` away. The `stormraven-vm` /
`stormraven-forensics` CLIs remain but their backends are not installed.

Pre-squashfs prune (Tiny only): dangling libvirtd/cups wants-symlinks, apt
lists (first online `apt-get update` restores them), docs except copyright
files, man/info/lintian/gtk-doc/help, non-English locales, unused Plymouth
themes, webapp `node_modules`/`.next/cache`, `__pycache__`. Kernel, modules
and firmware are **not** pruned — hardware coverage is worth more than the
bytes, and that is the floor under Tiny's size.

## Expected size — estimate, not a measurement

No Tiny ISO has been built with this change yet. Removing the groups above
from a 2.15 GB ISO, allowing for shared libraries that stay (GTK, Mesa,
Xorg drivers), should land around **0.7–1.0 GB**, with the kernel/modules/
firmware payload deciding where in that range. Do not quote a tighter number
until a CI build produces one.

## Verify the next build

1. Dispatch **Build StormRaven ISOs** with `edition: tiny`. (The workflow's
   `|| TINY=1` fallback is now redundant and can mask a first-attempt
   failure by retrying into the same work dir — worth removing in a workflow
   edit, not done here.)
2. Log must show `Edition: Tiny -> …/StormRavenOS-Tiny-26.04-amd64.iso` and
   the `[5.9/7] Tiny prune` before/after `du -sh` lines.
3. Artifact ISO is Tiny-named; record its real size and SHA-256.
4. `casper/filesystem.manifest` must contain `python3-gi`, `gir1.2-gtk-3.0`,
   `openbox`, `parted` and must **not** contain `gnome-shell`,
   `google-chrome-stable`, `falkon`, `qemu-system-x86`, `sleuthkit`.
5. QEMU/OVMF boot like the 2026-12-17 trial: desktop (Ethereal Void + HUD)
   with no FAILED units or panics; HUD window actually opens (that is the
   GTK-dependency test); `stormraven-installer --verify-mode` runs.
6. Only then publish, under whatever tag the release workstream chooses.
