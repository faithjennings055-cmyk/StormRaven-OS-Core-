# Faith — StormRaven OS bootloader

Faith is StormRaven's own UEFI bootloader, written from scratch in
freestanding C (`faith.c`, ~700 lines). No GRUB code, no systemd-boot
code, no gnu-efi — the UEFI types and protocols it uses are defined in
the source from the UEFI specification. It compiles with clang + lld
to a ~12 KB `Faith.efi` (PE32+ EFI application, x86_64).

Luci's directive, 2026-12-23: *"dont use grub" → "make our own
bootloader"* → name: **Faith**.

## What it does

1. Opens the ESP it was loaded from (`LoadedImage.DeviceHandle`).
2. Reads `\EFI\StormRaven\faith.conf` (fallback `\EFI\BOOT\faith.conf`).
   No config = fail closed, it never guesses a kernel.
3. Verifies SHA-256 of kernel and initrd against the pins in
   `faith.conf` when present. Mismatch = refuse to boot.
4. Menu line with countdown (`timeout` seconds): Enter boots now,
   Esc aborts back to firmware.
5. `LoadImage()`s the kernel **by file path on the ESP**, so the Linux
   EFI stub inherits the ESP as its device and can open the initrd.
   Command line passed as LoadOptions:
   `initrd=\EFI\StormRaven\initrd.img root=UUID=<root> ro ...`
   then `StartImage()`.

## Installed-disk layout (written by stormraven-installer)

```
ESP (512 MiB FAT32, GPT partition 1)
  EFI/StormRaven/Faith.efi      <- Faith
  EFI/StormRaven/faith.conf     <- config + root UUID + SHA-256 pins
  EFI/StormRaven/vmlinuz        <- kernel copy (EFI-stub bzImage)
  EFI/StormRaven/initrd.img     <- initramfs copy
  EFI/BOOT/BOOTX64.EFI          <- Faith again (removable fallback)
root (ext4, GPT partition 2)    <- no /boot/grub, no GRUB packages
```

No BIOS boot partition, no GRUB anywhere on the installed disk.
The installer also drops `/etc/kernel/postinst.d/faith` on the
installed system so kernel updates refresh the ESP copies and re-pin
the hashes. An NVRAM entry (`StormRaven OS (Faith)`) is created with
efibootmgr when firmware allows; the `EFI/BOOT/BOOTX64.EFI` fallback
is the asserted path.

ESP size: kernel (~15 MB) + initrd (tens of MB; Ubuntu edition is the
fat one) must fit 512 MiB alongside Faith. The installer asserts the
copies fit and are byte-identical to the rootfs originals.

## Build

```sh
make            # clang + ld.lld -> Faith.efi
make test-sha256
```

The ISO builder compiles Faith on the build host and stages it into
the rootfs at `/usr/lib/stormraven/Faith.efi`; the installer copies it
from there. CI compiles Faith and runs the SHA-256 known-answer test
on every PR.

## Honest limits (v1)

- **Unsigned.** Secure Boot must be disabled, or Faith enrolled via
  MOK by the machine owner, until StormRaven has a signing key
  firmware trusts. Faith does not bypass Secure Boot. (The old
  unsigned-GRUB install had the same limit.)
- **UEFI x86_64 only.** No BIOS/Legacy, no 32-bit UEFI, no
  chainloading Windows/other OSes, one boot entry, no menu editing.
- **Hash pin ≠ signature.** Whoever can rewrite the ESP can rewrite
  `faith.conf`. The pin catches corruption/mismatch, not a hostile
  ESP writer. Signing is the future fix, same gate as Secure Boot.
- **Kernel must be EFI-stub** (`CONFIG_EFI_STUB`) — the Ubuntu kernel
  StormRaven ships is.
- **Live ISO still boots via GRUB** (hybrid BIOS/UEFI ISO9660 via
  grub-mkrescue on the build host only; no GRUB packages ship in the
  rootfs anymore). Plan: once Faith is VM-proven on installed disks,
  evaluate Faith as the ISO's UEFI loader too (kernel+initrd inside
  the El Torito EFI image) and drop GRUB entirely. BIOS live boot
  would still need a legacy loader or be dropped.
- **Not yet boot-proven.** Compile-checked + SHA-256 tested in CI.
  Proof gate unchanged: VM live boot, blank-disk install, boot
  without ISO, wrong-password rejection — now through Faith — before
  any install/publish claim.
