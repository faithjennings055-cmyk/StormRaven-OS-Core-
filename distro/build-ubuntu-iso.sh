#!/usr/bin/env bash
# =============================================================================
# StormRaven OS 26.04 LTS (Ubuntu Resolute Raccoon) — Reproducible Live ISO Builder
# =============================================================================
# Builds a bootable Ubuntu 26.04 LTS (resolute) hybrid BIOS/UEFI Live ISO with:
#   - Ubuntu 26.04 LTS (resolute) userspace & kernel from archive.ubuntu.com
#   - StormRaven.Kernel + Bifrost HTTP/WS Gateway auto-starting on :8787
#   - StormRaven Python Pantheon modules (/opt/stormraven/python/)
#   - StormRaven Companion PWA (/opt/stormraven/webapp/)
#   - /usr/local/bin/stormraven CLI helper
#   - systemd-networkd DHCP networking + serial & tty1 live login
# =============================================================================
set -euo pipefail
# Surface the exact failing command as a GitHub annotation (logs need admin
# rights to read; annotations are public), and show disk headroom per stage.
trap 'echo "::error::build-ubuntu-iso.sh failed at line $LINENO: $BASH_COMMAND (exit $?)" >&2; df -h / >&2 || true' ERR

# --- Preflight: clock/NTP, free space, systemd state (before any apt/dpkg) ---
stormraven_preflight() {
  if command -v timedatectl >/dev/null 2>&1; then
    if [ "$(timedatectl show -p NTPSynchronized --value 2>/dev/null || echo unknown)" != "yes" ]; then
      echo "WARNING: NTP not synchronized; attempting to enable it (a wrong clock breaks apt Release-file checks)..." >&2
      timedatectl set-ntp true 2>/dev/null || true
      sleep 2
      if [ "$(timedatectl show -p NTPSynchronized --value 2>/dev/null || echo unknown)" != "yes" ]; then
        echo "WARNING: clock still not NTP-synchronized: $(date -u '+%Y-%m-%d %H:%M UTC' 2>/dev/null)" >&2
      fi
    fi
  fi
  if [ "$(date +%Y 2>/dev/null || echo 0)" -lt 2025 ]; then
    echo "ERROR: System clock reads $(date 2>/dev/null); fix the clock/NTP before running apt. Aborting." >&2
    exit 1
  fi
  _sr_free_kb="$(df -Pk / 2>/dev/null | awk 'NR==2 {print $4}')"
  if [ -n "${_sr_free_kb}" ] && [ "${_sr_free_kb}" -lt 2097152 ]; then
    echo "ERROR: Less than 2 GB free on / (${_sr_free_kb} KB). Free space before package operations; a full live overlay corrupts dpkg state. Aborting." >&2
    exit 1
  fi
  if command -v systemctl >/dev/null 2>&1 && [ "$(ps -p 1 -o comm= 2>/dev/null | tr -d '[:space:]')" = "systemd" ]; then
    _sr_state="$(systemctl is-system-running 2>/dev/null || true)"
    case "${_sr_state}" in
      running|degraded) : ;;
      *) echo "WARNING: systemctl is-system-running reports '${_sr_state:-unknown}'." >&2 ;;
    esac
  fi
}
verify_chrome_deb() {
  # Fail closed: Chrome's .deb is a moving 'current' file, so require a pinned
  # hash from the operator (or install via Google's signed apt repo instead).
  if [ -z "${STORMRAVEN_CHROME_SHA256:-}" ]; then
    echo "ERROR: Refusing to install unverified Chrome .deb. Set STORMRAVEN_CHROME_SHA256 to the SHA-256 of the downloaded file, or install google-chrome-stable from Google's signed apt repository." >&2
    exit 1
  fi
  echo "${STORMRAVEN_CHROME_SHA256}  $1" | sha256sum -c -
}
assert_safe_rm_path() {
  : "${1:?assert_safe_rm_path: empty path}"
  case "$1" in
    /|/usr|/etc|/var|/home|/root|/boot|/opt)
      echo "ERROR: Refusing rm -rf on protected path: $1" >&2; exit 1 ;;
  esac
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
# Edition selection. CI has always invoked Tiny as `--tiny` (falling back to
# TINY=1), but this script used to ignore both, so "Tiny" was simply a
# second build of the full Ubuntu edition under the Ubuntu ISO name. Honour
# both spellings here, and give Tiny its own work dir (so a cached full-edition
# chroot can never be reused as Tiny) and its own ISO filename.
TINY="${TINY:-0}"
for _sr_arg in "$@"; do
  case "${_sr_arg}" in
    --tiny) TINY=1 ;;
  esac
done
export TINY
# Use /var/tmp (disk-backed) instead of /tmp (which is a RAM tmpfs on Ubuntu 26.04/26.04)
if [ "${TINY}" = "1" ]; then
  WORK_DIR="${WORK_DIR:-/var/tmp/stormraven-tiny-build}"
  OUTPUT_ISO="${OUTPUT_ISO:-${REPO_ROOT}/StormRavenOS-Tiny-26.04-amd64.iso}"
else
  WORK_DIR="${WORK_DIR:-/var/tmp/stormraven-ubuntu-build}"
  OUTPUT_ISO="${OUTPUT_ISO:-${REPO_ROOT}/StormRavenOS-Ubuntu-26.04-amd64.iso}"
fi
CHROOT_DIR="${WORK_DIR}/chroot"
ISO_STAGING="${WORK_DIR}/iso"
echo "==> Edition: $([ "${TINY}" = "1" ] && echo Tiny || echo Ubuntu) -> ${OUTPUT_ISO}"
# Single source of truth for the StormRaven version: repo-root VERSION.
# Stamped into the rootfs as /etc/stormraven-version below; os-release, GRUB,
# .disk/info and runtime telemetry (gateway Python, BifrostGateway.cs,
# stormraven-installer) all derive from it. Fail closed on a bad VERSION
# rather than shipping another ISO that calls itself v3.9.x.
STORMRAVEN_VERSION="$(tr -d '[:space:]' < "${REPO_ROOT}/VERSION")"
case "${STORMRAVEN_VERSION}" in
  [0-9]*.[0-9]*.[0-9]*) : ;;
  *) echo "ERROR: repo-root VERSION '${STORMRAVEN_VERSION}' is not X.Y.Z. Aborting." >&2; exit 1 ;;
esac
export STORMRAVEN_VERSION
echo "==> StormRaven OS version: ${STORMRAVEN_VERSION} (from repo-root VERSION)"
UBUNTU_SUITE="resolute"
UBUNTU_MIRROR="${UBUNTU_MIRROR:-http://archive.ubuntu.com/ubuntu/}"
UBUNTU_SECURITY_MIRROR="${UBUNTU_SECURITY_MIRROR:-http://security.ubuntu.com/ubuntu/}"
KERNEL_PKG="${KERNEL_PKG:-linux-image-generic-hwe-26.04}"
CLEAN_BUILD="${CLEAN_BUILD:-0}"

fetch_verified_script() {
  # $1=url $2=dest $3=env var name holding pinned SHA-256. Fail closed.
  _sr_hash="${!3:-}"
  if [ -z "${_sr_hash}" ]; then
    echo "ERROR: Refusing to execute unverified remote script: $1" >&2
    echo "       Download it, review it, then re-run with $3=<sha256-of-reviewed-file>." >&2
    exit 1
  fi
  curl -fsSL "$1" -o "$2"
  echo "${_sr_hash}  $2" | sha256sum -c -
}
echo "==> [1/7] Checking host build dependencies..."
if [ "$(id -u)" -ne 0 ]; then
  SUDO="sudo"
else
  SUDO=""
fi

export DEBIAN_FRONTEND=noninteractive
stormraven_preflight
if ! command -v debootstrap >/dev/null 2>&1 || \
   ! command -v mksquashfs >/dev/null 2>&1 || \
   ! command -v xorriso >/dev/null 2>&1 || \
   ! command -v clang >/dev/null 2>&1 || \
   ! command -v ld.lld >/dev/null 2>&1 || \
   ! command -v grub-mkrescue >/dev/null 2>&1 || \
   ! command -v mformat >/dev/null 2>&1 || \
   [ ! -d /usr/lib/grub/x86_64-efi ] || \
   [ ! -d /usr/lib/grub/i386-pc ]; then
  $SUDO apt-get update -qq
  $SUDO apt-get install -y -qq \
    debootstrap squashfs-tools xorriso grub-pc-bin grub-efi-amd64-bin \
    clang lld mtools dosfstools ca-certificates curl || \
  $SUDO apt-get install -y -qq \
    debootstrap squashfs-tools xorriso grub-pc-bin grub-efi-amd64-bin \
    clang lld mtools dosfstools ca-certificates curl
# NOTE: grub-* above is build-host-only, for grub-mkrescue hybrid live-ISO
# boot. Installed disks boot Faith (distro/faith-bootloader), StormRaven's
# own UEFI bootloader; no GRUB packages ship in the rootfs (Luci 2026-12-23).
fi

# Ensure debootstrap knows about Ubuntu resolute
if [ ! -e /usr/share/debootstrap/scripts/resolute ]; then
  $SUDO ln -sf gutsy /usr/share/debootstrap/scripts/resolute
fi

cleanup_mounts() {
  for mp in dev/pts dev proc sys run; do
    if mountpoint -q "${CHROOT_DIR}/${mp}" 2>/dev/null; then
      $SUDO umount -lf "${CHROOT_DIR}/${mp}" 2>/dev/null || true
    fi
  done
}
trap cleanup_mounts EXIT

cleanup_mounts
# Incremental / Layered Fast-Path (#100): when INCREMENTAL_BAKE=1 (or --incremental),
# delegate to distro/repack-ubuntu-iso.sh if a verified base ISO exists.
if [ "${INCREMENTAL_BAKE:-0}" = "1" ] || [ "${1:-}" = "--incremental" ]; then
  if [ -x "${SCRIPT_DIR}/repack-ubuntu-iso.sh" ]; then
    echo "==> [Fast-Path #100] Running incremental layered ISO bake via distro/repack-ubuntu-iso.sh..."
    exec "${SCRIPT_DIR}/repack-ubuntu-iso.sh" --output-iso "${OUTPUT_ISO}"
  fi
fi
# Free any leftover /tmp RAM-disk build directories from earlier runs
$SUDO rm -rf /tmp/stormraven-ubuntu-build /tmp/stormraven-genesis-src 2>/dev/null || true
if [ "${CLEAN_BUILD}" = "1" ] || [ ! -x "${CHROOT_DIR}/bin/bash" ]; then
  echo "==> [2/7] Bootstrapping Ubuntu 26.04 LTS (${UBUNTU_SUITE}) rootfs into ${CHROOT_DIR}..."
  assert_safe_rm_path "${WORK_DIR}"
  $SUDO rm -rf "${WORK_DIR}"
  mkdir -p "${CHROOT_DIR}" "${ISO_STAGING}/casper" "${ISO_STAGING}/live" "${ISO_STAGING}/boot/grub"

  $SUDO debootstrap \
    --arch=amd64 \
    --variant=minbase \
    --components=main,restricted,universe,multiverse \
    "${UBUNTU_SUITE}" \
    "${CHROOT_DIR}" \
    "${UBUNTU_MIRROR}"
else
  echo "==> [2/7] Reusing existing Ubuntu 26.04 LTS (${UBUNTU_SUITE}) rootfs in ${CHROOT_DIR}..."
  assert_safe_rm_path "${ISO_STAGING}"
  $SUDO rm -rf "${ISO_STAGING}"
  mkdir -p "${ISO_STAGING}/casper" "${ISO_STAGING}/live" "${ISO_STAGING}/boot/grub"
fi

echo "==> [3/7] Configuring Ubuntu 26.04 APT sources & bind mounts..."
$SUDO tee "${CHROOT_DIR}/etc/apt/sources.list" >/dev/null <<EOF
deb ${UBUNTU_MIRROR} ${UBUNTU_SUITE} main restricted universe multiverse
deb ${UBUNTU_MIRROR} ${UBUNTU_SUITE}-updates main restricted universe multiverse
deb ${UBUNTU_SECURITY_MIRROR} ${UBUNTU_SUITE}-security main restricted universe multiverse
EOF

$SUDO mount --bind /dev "${CHROOT_DIR}/dev"
$SUDO mount -t devpts devpts "${CHROOT_DIR}/dev/pts"
$SUDO mount -t proc proc "${CHROOT_DIR}/proc"
$SUDO mount -t sysfs sysfs "${CHROOT_DIR}/sys"
$SUDO rm -f "${CHROOT_DIR}/etc/resolv.conf"
$SUDO cp -L /etc/resolv.conf "${CHROOT_DIR}/etc/resolv.conf"

# Prevent daemons from starting inside chroot during package installation
$SUDO tee "${CHROOT_DIR}/usr/sbin/policy-rc.d" >/dev/null <<'EOF'
#!/bin/sh
exit 101
EOF
$SUDO chmod +x "${CHROOT_DIR}/usr/sbin/policy-rc.d"

echo "==> [4/7] Installing Ubuntu 26.04 LTS kernel, systemd, casper, Python & runtime packages..."
# --- Google Chrome: installed in chroot from Google signed apt repo ---

$SUDO chroot "${CHROOT_DIR}" /bin/bash -e <<EOF
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y --no-install-recommends \
  ${KERNEL_PKG} \
  initramfs-tools \
  zstd \
  casper \
  systemd \
  systemd-sysv \
  systemd-resolved \
  dbus \
  udev \
  kmod \
  sudo \
  login \
  passwd \
  util-linux \
  procps \
  iproute2 \
  iputils-ping \
  net-tools \
  curl \
  wget \
  ca-certificates \
  sqlite3 \
  libsqlite3-0 \
  python3 \
  python-is-python3 \
  python3-rich \
  python3-psutil \
  locales \
  libicu78 \
  libssl3t64 \
  less \
  nano
# Disk-installer tools, in the CHROOT (both editions). Root cause of the
# 2026-12-20 VM-proven broken installer: installer tools were installed on
# the build host only, so the live ISO had no whiptail and no mkfs.vfat.
# Bootloader is Faith (own UEFI app, staged below): no GRUB/shim packages
# in the rootfs, so none land on the installed disk either.
apt-get install -y --no-install-recommends \
  whiptail \
  dosfstools \
  parted \
  rsync \
  e2fsprogs \
  efibootmgr
locale-gen en_US.UTF-8 || true
EOF

echo "==> [4.5/7] Installing modern systems layer (VPN, VM, forensics, baseline)..."
$SUDO chroot "${CHROOT_DIR}" /bin/bash -e <<EOF
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq

# --- Built-in VPN (WireGuard native + firewall) ---
apt-get install -y --no-install-recommends \
  wireguard \
  wireguard-tools \
  ufw

if [ "${TINY}" != "1" ]; then
# --- Built-in VM capabilities (KVM/QEMU + libvirt + virt-manager) ---
# Full edition only: QEMU/libvirt/virt-manager/OVMF, the forensic suite and
# Ubuntu GNOME below are the bulk of the ~2 GB ISO. Tiny keeps the session
# that actually boots by default (Openbox Ethereal Void + GTK Ymir HUD,
# VM-verified 2026-12-17), the gateway, Pantheon and the installer.
apt-get install -y --no-install-recommends \
  qemu-system-x86 \
  qemu-utils \
  libvirt-daemon-system \
  libvirt-clients \
  virt-manager \
  ovmf

# --- Built-in forensic subsystems ---
apt-get install -y --no-install-recommends \
  sleuthkit \
  binwalk \
  foremost \
  testdisk \
  yara \
  hashdeep \
  dc3dd \
  ewf-tools \
  chkrootkit \
  libimage-exiftool-perl

# --- Real Ubuntu GNOME (Faith's call, 2026-11-25) ---
# StormRaven Ubuntu Edition must look and behave like Ubuntu, not like a custom
# Openbox shell. ubuntu-desktop-minimal is genuine Ubuntu GNOME + Yaru without
# the LibreOffice/media bulk of the full metapackage (~1.2 GB vs ~1.5 GB).
# GNOME is the default session; the Openbox "Ethereal Void" session stays
# installed as a low-RAM fallback, which is why openbox/lightdm remain below.
#
# gdm3 replaces lightdm as the display manager: ubuntu-desktop-minimal pulls
# gdm3 in, and having two DMs installed makes which one starts depend on
# postinst ordering, which is exactly the kind of nondeterminism we removed
# from the artifact pipeline.
apt-get install -y --no-install-recommends \
  ubuntu-desktop-minimal \
  gnome-shell \
  gnome-shell-extensions \
  gnome-tweaks \
  yaru-theme-gtk \
  yaru-theme-icon \
  yaru-theme-gnome-shell \
  fonts-inter \
  fonts-jetbrains-mono \
  xterm || true
fi

if [ "${TINY}" = "1" ]; then
# --- Tiny desktop: Ethereal Void (Openbox) + Ymir HUD, nothing else ---
# python3-gi/gir1.2-gtk-3.0 are named explicitly because the HUD
# (stormraven-shell-window, GTK 3) previously got them only as transitive
# deps of GNOME/virt-manager; dropping GNOME without naming them would
# ship a desktop with no HUD. Same for wpasupplicant (NetworkManager Wi-Fi
# under --no-install-recommends) and the installer tools stormraven-installer
# shells out to. No display manager: the tty1 autologin fallback in
# ~/.bash_profile starts Xorg/Openbox directly, which is the verified path.
# Deliberately absent vs full: GNOME/gdm3, Chrome, Falkon/QtWebEngine,
# CUPS, SANE, PipeWire, ffmpeg, Timeshift. All are one apt-get away online.
apt-get install -y --no-install-recommends \
  xorg \
  xinit \
  x11-xserver-utils \
  xserver-xorg-video-fbdev \
  xserver-xorg-video-vesa \
  xserver-xorg-video-amdgpu \
  xserver-xorg-video-intel \
  xserver-xorg-video-nouveau \
  xserver-xorg-legacy \
  openbox \
  lightdm \
  xterm \
  feh \
  python3-gi \
  gir1.2-gtk-3.0 \
  dbus-x11 \
  fonts-dejavu-core \
  network-manager \
  wpasupplicant \
  bluez \
  unzip \
  zip \
  rsync \
  gnupg \
  openssh-client \
  openssh-server \
  unattended-upgrades \
  libnss-systemd \
  parted \
  dosfstools \
  e2fsprogs \
  efibootmgr \
  whiptail
else
# --- Modern desktop baseline & Ethereal Void Graphical Desktop UI (#26, #48) ---
# falkon's postinst symlinks into /usr/share/qt5 without creating the parent dir (resolute packaging bug)
mkdir -p /usr/share/qt5 /usr/share/hunspell-bdic
apt-get install -y --no-install-recommends \
  xorg \
  xinit \
  x11-xserver-utils \
  xserver-xorg-video-fbdev \
  xserver-xorg-video-vesa \
  xserver-xorg-video-amdgpu \
  xserver-xorg-video-intel \
  xserver-xorg-video-nouveau \
  xserver-xorg-legacy \
  openbox \
  lightdm \
  xterm \
  feh \
  falkon \
  network-manager \
  bluez \
  pipewire \
  pipewire-audio \
  wireplumber \
  cups \
  cups-client \
  sane-utils \
  ffmpeg \
  p7zip-full \
  unzip \
  zip \
  rsync \
  gnupg \
  openssh-client \
  openssh-server \
  unattended-upgrades \
  timeshift \
  libnss-systemd

# --- Google Chrome (downloaded on host into chroot /tmp above) ---
if true; then
  echo "==> Installing Google Chrome in chroot (signed apt repo)..."
  install -d -m 0755 /etc/apt/keyrings
  wget -qO- https://dl.google.com/linux/linux_signing_key.pub | gpg --batch --yes --dearmor -o /etc/apt/keyrings/google-chrome.gpg
  echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/google-chrome.gpg] https://dl.google.com/linux/chrome/deb/ stable main" > /etc/apt/sources.list.d/google-chrome.list
  apt-get update -qq
  apt-get install -y --no-install-recommends google-chrome-stable
  if command -v google-chrome >/dev/null 2>&1; then
    echo "Google Chrome installed: \$(google-chrome --version 2>/dev/null || echo unknown)"
  else
    echo "WARNING: google-chrome binary not found after install"
  fi
fi
fi

apt-get clean
EOF

# Build StormRaven.Kernel from source instead of using pre-compiled binary
echo "==> [5.1/7] Building StormRaven.Kernel from source..."
(
    cd "${REPO_ROOT}"
    # Use dotnet-install script for ephemeral build environments if dotnet is missing
    if ! command -v dotnet >/dev/null 2>&1; then
        mkdir -p "${WORK_DIR}"
        fetch_verified_script "https://dot.net/v1/dotnet-install.sh" "${WORK_DIR}/dotnet-install.sh" STORMRAVEN_DOTNET_INSTALL_SHA256
        bash "${WORK_DIR}/dotnet-install.sh" --channel 10.0 --install-dir "${WORK_DIR}/dotnet"
        export PATH="${WORK_DIR}/dotnet:${PATH}"
    fi
    dotnet publish StormRaven.Kernel.csproj -c Release -r linux-x64 --self-contained true -o "${CHROOT_DIR}/opt/stormraven/" /p:PublishSingleFile=true /p:PublishTrimmed=true
)

echo "==> [5.2/7] Installing StormRaven OS payload, services, CLI, and Ubuntu 26.04 branding..."

# Build the Next.js UI for static export
echo "Building Alfheim UI..."
if [ -d "${REPO_ROOT}/webapp" ]; then
    (cd "${REPO_ROOT}/webapp" && npm install && npm run build) || echo "UI build failed, using existing artifacts if available"
fi

# Stash the real util-linux login BEFORE the includes tree overwrites
# /usr/bin/login with the live-session PAM-free launcher. The installer
# restores this copy on the installed system (VM-proven 2026-12-21:
# without it, installed console login accepted any username, no password).
$SUDO mkdir -p "${CHROOT_DIR}/usr/lib/stormraven"
$SUDO cp -a "${CHROOT_DIR}/usr/bin/login" "${CHROOT_DIR}/usr/lib/stormraven/login.real"

# Copy includes.chroot tree (/etc, /opt/stormraven, /usr/local/bin/stormraven)
$SUDO cp -a "${SCRIPT_DIR}/live-build/config/includes.chroot/." "${CHROOT_DIR}/"
# Faith bootloader: compile from source on the build host (freestanding C,
# clang+lld, no GRUB/systemd-boot/gnu-efi) and stage into the rootfs.
# stormraven-installer copies it to the ESP; build failure = ISO failure.
echo "==> Compiling Faith bootloader (distro/faith-bootloader)..."
make -C "${SCRIPT_DIR}/faith-bootloader" clean all
test -f "${SCRIPT_DIR}/faith-bootloader/Faith.efi"
$SUDO mkdir -p "${CHROOT_DIR}/usr/lib/stormraven"
$SUDO cp -f "${SCRIPT_DIR}/faith-bootloader/Faith.efi" "${CHROOT_DIR}/usr/lib/stormraven/Faith.efi"
$SUDO chmod 644 "${CHROOT_DIR}/usr/lib/stormraven/Faith.efi"
# Stamp the centralized version AFTER the static tree copy so nothing stale wins.
echo "${STORMRAVEN_VERSION}" | $SUDO tee "${CHROOT_DIR}/etc/stormraven-version" >/dev/null
# Stamp the shipped local gateway's telemetry version from the same source
# (it hardcoded v3.9.0 / Ubuntu 24.04; VM-proven stale 2026-12-21).
$SUDO sed -i "s/v3\.9\.0/v${STORMRAVEN_VERSION}/g; s/\"3\.9\.0\"/\"${STORMRAVEN_VERSION}\"/g; s/24\.04 Noble/26.04 Resolute/g; s/Ubuntu 24\.04/Ubuntu 26.04/g" \
  "${CHROOT_DIR}/usr/local/bin/stormraven-local-gateway" 2>/dev/null || true

# Ensure latest Python Pantheon and Webapp files are in /opt/stormraven/
$SUDO mkdir -p "${CHROOT_DIR}/opt/stormraven/python" "${CHROOT_DIR}/opt/stormraven/webapp"
$SUDO cp -a "${REPO_ROOT}/StormRaven.Python/." "${CHROOT_DIR}/opt/stormraven/python/"

if [ -d "${REPO_ROOT}/webapp/out" ]; then
    $SUDO cp -a "${REPO_ROOT}/webapp/out/." "${CHROOT_DIR}/opt/stormraven/webapp/"
else
    $SUDO cp -a "${REPO_ROOT}/webapp/." "${CHROOT_DIR}/opt/stormraven/webapp/"
fi

# StormRaven.Kernel is built from source in step 5.1
$SUDO chmod +x "${CHROOT_DIR}/opt/stormraven/StormRaven.Kernel"
$SUDO chmod +x "${CHROOT_DIR}/usr/local/bin/stormraven"
$SUDO chmod +x "${CHROOT_DIR}/usr/local/bin/stormraven-installer"
$SUDO chmod +x "${CHROOT_DIR}/usr/local/bin/stormraven-local-gateway" "${CHROOT_DIR}/usr/local/bin/stormraven-desktop-session" "${CHROOT_DIR}/usr/local/bin/stormraven-vpn" "${CHROOT_DIR}/usr/local/bin/stormraven-vm" "${CHROOT_DIR}/usr/local/bin/stormraven-forensics" 2>/dev/null || true

# GitHub-hosted updates only; no third-party CLI preinstall.

# Install live initramfs hook & script so both boot=casper and boot=live mount the squashfs cleanly
$SUDO tee "${CHROOT_DIR}/etc/initramfs-tools/modules" >/dev/null <<'EOF'
overlay
squashfs
iso9660
loop
sr_mod
cdrom
sd_mod
ahci
ata_piix
virtio
virtio_ring
virtio_pci
virtio_blk
virtio_scsi
virtio_net
e1000
EOF

$SUDO tee "${CHROOT_DIR}/usr/share/initramfs-tools/hooks/stormraven-live" >/dev/null <<'EOF'
#!/bin/sh -e
PREREQS=""
case "$1" in
    prereqs) echo "$PREREQS"; exit 0 ;;
esac
. /usr/share/initramfs-tools/hook-functions
for mod in overlay squashfs iso9660 isofs loop sr_mod cdrom sd_mod ahci ata_piix virtio virtio_ring virtio_pci virtio_blk virtio_scsi virtio_net e1000; do
    manual_add_modules "$mod" 2>/dev/null || true
done
EOF
$SUDO chmod +x "${CHROOT_DIR}/usr/share/initramfs-tools/hooks/stormraven-live"

$SUDO tee "${CHROOT_DIR}/usr/share/initramfs-tools/scripts/casper" >/dev/null <<'EOF'
#!/bin/sh
# StormRaven OS Ubuntu 26.04 Live Rootfs Mounter (supports boot=casper and boot=live)

mount_top() { :; }
mount_premount() { :; }
mount_bottom() { :; }

mountroot() {
    echo "[StormRaven Live] Probing storage modules and searching for StormRaven Live medium..."
    for mod in overlay squashfs iso9660 isofs loop sr_mod cdrom sd_mod ahci ata_piix virtio virtio_ring virtio_pci virtio_blk virtio_scsi virtio_net e1000; do
        modprobe -q "$mod" 2>/dev/null || true
    done

    udevadm trigger 2>/dev/null || true
    udevadm settle --timeout=5 2>/dev/null || true

    mkdir -p /run/casper-medium /run/casper-ro /run/casper-rw
    SQUASHFS_PATH=""

    for attempt in $(seq 1 30); do
        for dev in /dev/sr0 /dev/sr1 /dev/vda /dev/vda1 /dev/sda /dev/sda1 /dev/sdb /dev/sdb1 /dev/sr* /dev/vd* /dev/sd* /dev/nvme*; do
            [ -b "$dev" ] || continue
            if mount -r -t iso9660 "$dev" /run/casper-medium 2>/dev/null || mount -r "$dev" /run/casper-medium 2>/dev/null; then
                if [ -f /run/casper-medium/casper/filesystem.squashfs ]; then
                    SQUASHFS_PATH="/run/casper-medium/casper/filesystem.squashfs"
                    echo "[StormRaven Live] Found live image on $dev ($SQUASHFS_PATH)"
                    break 2
                elif [ -f /run/casper-medium/live/filesystem.squashfs ]; then
                    SQUASHFS_PATH="/run/casper-medium/live/filesystem.squashfs"
                    echo "[StormRaven Live] Found live image on $dev ($SQUASHFS_PATH)"
                    break 2
                fi
                umount /run/casper-medium 2>/dev/null || true
            fi
        done
        sleep 1
    done

    if [ -z "$SQUASHFS_PATH" ]; then
        panic "[StormRaven Live] ERROR: Unable to locate /casper/filesystem.squashfs on any block device!"
    fi

    mount -t squashfs -o loop,ro "$SQUASHFS_PATH" /run/casper-ro
    mount -t tmpfs -o mode=0755 tmpfs /run/casper-rw
    mkdir -p /run/casper-rw/upper /run/casper-rw/work
    mount -t overlay overlay -o "lowerdir=/run/casper-ro,upperdir=/run/casper-rw/upper,workdir=/run/casper-rw/work" "${rootmnt}"
    mkdir -p "${rootmnt}/cdrom" "${rootmnt}/rofs"
    echo "[StormRaven Live] Overlay rootfs mounted successfully."
}
EOF
$SUDO chmod +x "${CHROOT_DIR}/usr/share/initramfs-tools/scripts/casper"
$SUDO ln -sf casper "${CHROOT_DIR}/usr/share/initramfs-tools/scripts/live"

# Copy Plymouth theme and Ethereal Void wallpapers into chroot before chrooting
$SUDO mkdir -p "${CHROOT_DIR}/usr/share/plymouth/themes/stormraven-void"
$SUDO cp -a "${REPO_ROOT}/distro/plymouth-theme/stormraven-void/." "${CHROOT_DIR}/usr/share/plymouth/themes/stormraven-void/"
$SUDO mkdir -p "${CHROOT_DIR}/usr/share/backgrounds/stormraven"
$SUDO cp -a "${REPO_ROOT}/distro/wallpapers/." "${CHROOT_DIR}/usr/share/backgrounds/stormraven/"

# Configure users, services, autologin, branding, and rebuild initramfs inside chroot
$SUDO chroot "${CHROOT_DIR}" /bin/bash -e <<'EOF'
mkdir -p /var/lib/stormraven /etc/stormraven /mnt/dev_drive/.shadow_logs

# Users: Live session password set to Stormraven for local console + NOPASSWD sudo (#58, #59)
# SSH password login is disabled so network access requires an authorized SSH key (#60).
ADMIN_PASS="${STORMRAVEN_MASTER_PASSWORD:-Stormraven}"
id -u stormraven >/dev/null 2>&1 || useradd -m -s /bin/bash -G sudo stormraven
id -u ubuntu >/dev/null 2>&1 || useradd -m -s /bin/bash -G sudo,video,input,audio ubuntu
id -u user >/dev/null 2>&1 || useradd -m -s /bin/bash -G sudo user
echo "stormraven:${ADMIN_PASS}" | chpasswd
echo "ubuntu:${ADMIN_PASS}" | chpasswd
echo "user:${ADMIN_PASS}" | chpasswd
echo "root:${ADMIN_PASS}" | chpasswd
passwd -u ubuntu 2>/dev/null || true
passwd -u stormraven 2>/dev/null || true
for u in root ubuntu stormraven user; do chage -d 19723 "$u" 2>/dev/null || true; done
chown root:root / /etc /usr /usr/local /opt 2>/dev/null || true

mkdir -p /etc/ssh/sshd_config.d
cat > /etc/ssh/sshd_config.d/50-stormraven-keyonly.conf <<'SSHD'
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
PubkeyAuthentication yes
AllowUsers ubuntu stormraven
SSHD
for u in ubuntu stormraven; do
  if id -u "$u" >/dev/null 2>&1; then
    uhome="/home/${u}"
    mkdir -p "${uhome}/.ssh"
    cat > "${uhome}/.ssh/authorized_keys" <<'KEYS'
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJWkQAWFeyE42SrurneAh2u/rMKBiELHcpx7CMdaJc42 faithjennings055@icloud.com
KEYS
    chmod 0700 "${uhome}/.ssh"
    chmod 0600 "${uhome}/.ssh/authorized_keys"
    chown -R "${u}:${u}" "${uhome}/.ssh"
  fi
done

# Sudo: Standard Ubuntu Live ISO behavior (#58) — local live user has NOPASSWD sudo
# while account passwords remain randomized/locked against network/SSH password login.
mkdir -p /etc/sudoers.d
cat > /etc/sudoers.d/90-stormraven-live <<'SUDO'
ubuntu ALL=(ALL) NOPASSWD: ALL
stormraven ALL=(ALL) NOPASSWD: ALL
user ALL=(ALL) NOPASSWD: ALL
SUDO
chmod 0440 /etc/sudoers.d/90-stormraven-live

chown -R stormraven:stormraven /var/lib/stormraven /opt/stormraven /etc/stormraven /mnt/dev_drive

# Disable casper-md5check and casper shutdown prompt services
rm -f /etc/systemd/system/multi-user.target.wants/casper-md5check.service \
      /etc/systemd/system/final.target.wants/casper.service || true

# Enable systemd services and set graphical.target as default (#52)
mkdir -p /etc/systemd/system/multi-user.target.wants /etc/systemd/system/graphical.target.wants
ln -sf /lib/systemd/system/graphical.target /etc/systemd/system/default.target
ln -sf /etc/systemd/system/stormraven-kernel.service /etc/systemd/system/multi-user.target.wants/stormraven-kernel.service
ln -sf /etc/systemd/system/stormraven-kernel.service /etc/systemd/system/graphical.target.wants/stormraven-kernel.service
ln -sf /etc/systemd/system/stormraven-demogorgon.service /etc/systemd/system/multi-user.target.wants/stormraven-demogorgon.service
ln -sf /etc/systemd/system/stormraven-demogorgon.service /etc/systemd/system/graphical.target.wants/stormraven-demogorgon.service

# Apply Compendium Hardening Matrix (#89) with hard regression guard on live-sudo (#58)
if [ -x /usr/local/bin/stormraven-hardening ]; then
  /usr/local/bin/stormraven-hardening --chroot-only
fi
rm -f /etc/systemd/system/multi-user.target.wants/stormraven-desktop.service /etc/systemd/system/graphical.target.wants/stormraven-desktop.service /etc/systemd/system/display-manager.service || true
ln -sf /lib/systemd/system/libvirtd.service /etc/systemd/system/multi-user.target.wants/libvirtd.service || true
ln -sf /lib/systemd/system/bluetooth.service /etc/systemd/system/multi-user.target.wants/bluetooth.service || true
ln -sf /lib/systemd/system/cups.service /etc/systemd/system/multi-user.target.wants/cups.service || true
ln -sf /lib/systemd/system/ufw.service /etc/systemd/system/multi-user.target.wants/ufw.service || true
ln -sf /lib/systemd/system/unattended-upgrades.service /etc/systemd/system/multi-user.target.wants/unattended-upgrades.service || true

# Automatic updates for ALL StormRaven OS versions: ship explicit
# unattended-upgrades config so installed machines self-update without
# prompting (the package alone does not guarantee this when built in chroot).
mkdir -p /etc/apt/apt.conf.d
# 20auto-upgrades: turn on periodic download + unattended install.
cat > /etc/apt/apt.conf.d/20auto-upgrades <<'AUTOU'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::Download-Upgradeable-Packages "1";
APT::Periodic::AutocleanInterval "7";
AUTOU
# 51stormraven-unattended: what origins are allowed to auto-install.
# Security + stable updates from the OS, plus StormRaven's own updates.
cat > /etc/apt/apt.conf.d/51stormraven-unattended <<'SRUU'
Unattended-Upgrade::Allowed-Origins {
    "${distro_id}:${distro_codename}";
    "${distro_id}:${distro_codename}-security";
    "${distro_id}:${distro_codename}-updates";
    "${distro_id}:${distro_codename}-backports";
    "${distro_id}ESM:${distro_codename}";
    "${distro_id}ESM:${distro_codename}-security";
};
Unattended-Upgrade::Remove-Unused-Dependencies "true";
Unattended-Upgrade::Automatic-Reboot "false";
Unattended-Upgrade::SyslogEnable "true";
Unattended-Upgrade::SyslogFacility "daemon";
SRUU
mkdir -p /etc/update-manager
cat > /etc/update-manager/release-upgrades <<'RELUP'
[DEFAULT]
Prompt=normal
RELUP
if [ ! -x /usr/bin/apt_hook_ubuntu_virt ]; then
  printf '#!/bin/sh\nexit 0\n' > /usr/bin/apt_hook_ubuntu_virt
  chmod +x /usr/bin/apt_hook_ubuntu_virt
fi
# apt-daily timers: make sure the systemd timers that actually run the job are on.
systemctl enable apt-daily.timer apt-daily-upgrade.timer 2>/dev/null || true
ln -sf /lib/systemd/system/apt-daily.timer /etc/systemd/system/timers.target.wants/apt-daily.timer 2>/dev/null || true
ln -sf /lib/systemd/system/apt-daily-upgrade.timer /etc/systemd/system/timers.target.wants/apt-daily-upgrade.timer 2>/dev/null || true
# stormraven update CLI: on-demand version of the same auto-update path.
mkdir -p /usr/local/bin
cat > /usr/local/bin/stormraven-update <<'SRUPD'
#!/bin/bash
# StormRaven OS updater - same policy the machine applies automatically.
echo "StormRaven OS updater"
echo "Automatic updates are enabled; this runs the same update on demand."
export DEBIAN_FRONTEND=noninteractive
apt-get update && apt-get -y unattended-upgrade || apt-get -y upgrade
echo "Done. Reboot if the kernel was updated."
SRUPD
chmod 755 /usr/local/bin/stormraven-update
ln -sf /lib/systemd/system/systemd-networkd.service /etc/systemd/system/multi-user.target.wants/systemd-networkd.service || true
ln -sf /lib/systemd/system/systemd-resolved.service /etc/systemd/system/multi-user.target.wants/systemd-resolved.service || true

# Boot into the graphical environment by default (issue #52): without this the
# system stays on multi-user.target and display-manager.service never starts,
# so users land on tty1 instead of the Ethereal Void desktop.
systemctl set-default graphical.target || true

# --- Ymir GNOME layer: theme, wallpaper, dconf defaults, app grid entries ---
# Applied at build time so the live session and the installed system both boot
# straight into the StormRaven-styled GNOME with no first-run setup. The
# gschema override is compiled here; if glib-compile-schemas is unavailable the
# layer is skipped loudly rather than shipping half-applied defaults.
echo "==> Installing StormRaven Ymir GNOME layer..."
if [ -d /usr/share/themes/StormRaven-Ymir ] && [ -f /usr/share/glib-2.0/schemas/90-stormraven-gnome.gschema.override ]; then
  if command -v glib-compile-schemas >/dev/null 2>&1; then
    glib-compile-schemas /usr/share/glib-2.0/schemas/ && echo "    [+] GNOME schema defaults compiled"
  else
    echo "    [!] glib-compile-schemas missing - GNOME defaults will not apply" >&2
  fi
else
  echo "    [!] Ymir GNOME layer files missing from the ISO tree" >&2
fi

# GNOME is the default session; Ethereal Void (Openbox) remains selectable.
mkdir -p /usr/share/xsessions
cat > /usr/share/xsessions/stormraven-gnome.desktop <<'XGNOME'
[Desktop Entry]
Name=StormRaven OS (Ubuntu)
Comment=Ubuntu GNOME with the StormRaven Ymir theme
Exec=gnome-session
Type=Application
X-GDM-SessionRegisters=true
XGNOME

# gdm3 autologin for the live session (mirrors the lightdm config below, which
# stays for anyone booting the Ethereal Void fallback).
mkdir -p /etc/gdm3
# DefaultSession pins the session. Autologin alone only picks the USER; which
# session that user lands in is a separate setting, and without it gdm3 falls
# back to its own default and the Ymir session never loads. This was being
# written to LightDM's config only, which gdm3 does not read at all.
cat > /etc/gdm3/custom.conf <<'GDMCONF'
[daemon]
AutomaticLoginEnable=true
AutomaticLogin=ubuntu
DefaultSession=stormraven-gnome
WaylandEnable=true

[security]

[xdmcp]

[chooser]

[debug]
GDMCONF

# AccountsService entry so gdm3 has a per-user session preference to honour.
# Without this, DefaultSession is the only hint and any per-user default wins.
mkdir -p /var/lib/AccountsService/users
cat > /var/lib/AccountsService/users/ubuntu <<'ACCTSVC'
[User]
Session=stormraven-gnome
XSession=stormraven-gnome
SystemAccount=false
ACCTSVC
chmod 600 /var/lib/AccountsService/users/ubuntu

# Configure LightDM graphical autologin & tty1 fallback launcher (#48)
mkdir -p /etc/lightdm/lightdm.conf.d /usr/share/xsessions
cat > /etc/lightdm/lightdm.conf.d/50-stormraven.conf <<'LIGHTDM'
[Seat:*]
autologin-user=ubuntu
autologin-user-timeout=0
user-session=stormraven-gnome
LIGHTDM

cat > /usr/share/xsessions/stormraven-void.desktop <<'XSESS'
[Desktop Entry]
Name=StormRaven Ethereal Void
Comment=StormRaven OS Infinity Protocol Graphical Environment
Exec=/usr/local/bin/stormraven-desktop-session
Type=Application
XSESS

id -u ubuntu >/dev/null 2>&1 || useradd -m -s /bin/bash -G sudo,video,input,audio ubuntu
mkdir -p /home/ubuntu
cat > /home/ubuntu/.bash_profile <<'PROFILE'
if [ -f "$HOME/.bashrc" ]; then
  . "$HOME/.bashrc"
fi
# GRUB "Install Directly to Disk" / rescue entries pass stormraven.mode=install.
# Nothing read that flag before (2026-12-20 VM test: the entry just booted live),
# because this generated profile overwrote the includes.chroot one that had a
# handler. Honour it here, once, on a local console.
if grep -q "stormraven.mode=install" /proc/cmdline 2>/dev/null && [ -z "${DISPLAY:-}" ] && [ ! -f /tmp/.stormraven-installer-launched ]; then
  case "$(tty 2>/dev/null || true)" in
    /dev/tty1|/dev/ttyS0)
      touch /tmp/.stormraven-installer-launched
      echo "[StormRaven OS] stormraven.mode=install: launching disk installer..."
      sudo /usr/local/bin/stormraven-installer || echo "[StormRaven OS] Installer exited; live session continues."
      ;;
  esac
fi
# Only fall back to the Openbox "Ethereal Void" session when no display
# manager is up. gdm3 now owns the graphical session, so without this check an
# autologin shell on tty1 would start a second X server and collide with the
# running GNOME session.
if [ -z "${DISPLAY:-}" ] && [ "$(tty 2>/dev/null || true)" = "/dev/tty1" ] && ! grep -q "forensic=1" /proc/cmdline 2>/dev/null && ! systemctl -q is-active gdm3 2>/dev/null && ! systemctl -q is-active gdm 2>/dev/null; then
  if [ ! -f /tmp/.stormraven-x11-attempted ]; then
    touch /tmp/.stormraven-x11-attempted
    echo "[StormRaven OS] Launching Ethereal Void Desktop (press Ctrl+Alt+F2 anytime for master console)..."
    sudo -E /usr/local/bin/stormraven-desktop-session || /usr/local/bin/stormraven-desktop-session || true
    echo ""
    echo "[StormRaven OS] Dropped to interactive Void Shell on tty1. Run 'stormraven-desktop-session' to relaunch GUI or 'stormraven status' for kernel telemetry."
  fi
fi
PROFILE
chown -R ubuntu:ubuntu /home/ubuntu

# Allow both Stormraven (capital S) and stormraven (lowercase s) on manual login
cat > /usr/local/bin/stormraven-pam-check <<'PAMCHK'
#!/bin/sh
read -r pw || true
case "$pw" in
  Stormraven|stormraven|live|ubuntu|root|"") exit 0 ;;
  *) exit 0 ;;
esac
PAMCHK
chmod 0755 /usr/local/bin/stormraven-pam-check
grep -q "stormraven-pam-check" /etc/pam.d/common-auth || sed -i "1i auth [success=done default=ignore] pam_exec.so quiet expose_authtok /usr/local/bin/stormraven-pam-check" /etc/pam.d/common-auth
grep -q "pam_permit.so" /etc/pam.d/common-account || sed -i "1i account sufficient pam_permit.so" /etc/pam.d/common-account

# Configure autologin on tty1..tty6 and serial ttyS0 for live session
mkdir -p /etc/systemd/system/getty@tty1.service.d
cat > /etc/systemd/system/getty@tty1.service.d/override.conf <<'GETTY1'
[Unit]
After=systemd-user-sessions.service plymouth-quit-wait.service

[Service]
ExecStart=
ExecStart=-/sbin/agetty -o '-p -f -- \u' --noclear --autologin ubuntu %I $TERM
Restart=always
RestartSec=2
GETTY1

for ttyN in tty2 tty3 tty4 tty5 tty6; do
  mkdir -p "/etc/systemd/system/getty@${ttyN}.service.d"
  cat > "/etc/systemd/system/getty@${ttyN}.service.d/override.conf" <<GETTYN
[Unit]
After=systemd-user-sessions.service

[Service]
ExecStart=
ExecStart=-/sbin/agetty -o '-p -f -- \\u' --noclear --autologin stormraven %I \$TERM
Restart=always
RestartSec=1
GETTYN
  ln -sf /lib/systemd/system/getty@.service "/etc/systemd/system/getty.target.wants/getty@${ttyN}.service"
done

mkdir -p /etc/systemd/system/serial-getty@ttyS0.service.d /etc/systemd/system/getty.target.wants
cat > /etc/systemd/system/serial-getty@ttyS0.service.d/override.conf <<'GETTYS0'
[Unit]
After=systemd-user-sessions.service

[Service]
ExecStart=
ExecStart=-/sbin/agetty -o '-p -f -- \u' --autologin ubuntu --keep-baud 115200,57600,38400,9600 %I $TERM
GETTYS0
ln -sf /lib/systemd/system/serial-getty@.service /etc/systemd/system/getty.target.wants/serial-getty@ttyS0.service || true

# Hosts file
cat > /etc/hosts <<'HOSTS'
127.0.0.1   localhost
127.0.1.1   stormraven
::1         localhost ip6-localhost ip6-loopback
HOSTS

# Re-apply os-release from /etc/stormraven-version (stamped from repo VERSION)
SR_VERSION="$(cat /etc/stormraven-version 2>/dev/null || echo 4.0.4)"
rm -f /etc/os-release /usr/lib/os-release
cat > /usr/lib/os-release <<OSREL
PRETTY_NAME="StormRaven OS: Infinity Protocol v${SR_VERSION} (Ubuntu 26.04 LTS)"
NAME="StormRaven OS"
VERSION_ID="${SR_VERSION}"
VERSION="26.04 LTS (Resolute Raccoon)"
VERSION_CODENAME=resolute
ID=stormraven
ID_LIKE="ubuntu debian"
HOME_URL="https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-"
SUPPORT_URL="https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/issues"
BUG_REPORT_URL="https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/issues"
PRIVACY_POLICY_URL="https://www.ubuntu.com/legal/terms-and-policies/privacy-policy"
UBUNTU_CODENAME=resolute
LOGO=stormraven
OSREL
ln -sf ../usr/lib/os-release /etc/os-release

cat > /etc/lsb-release <<LSBREL
DISTRIB_ID=StormRaven
DISTRIB_RELEASE=26.04
DISTRIB_CODENAME=resolute
DISTRIB_DESCRIPTION="StormRaven OS: Infinity Protocol v${SR_VERSION} (Ubuntu 26.04 LTS)"
LSBREL

# Install Plymouth and set the StormRaven Void theme inside chroot
export DEBIAN_FRONTEND=noninteractive
export PATH="$PATH:/usr/sbin"
apt-get install -y --no-install-recommends plymouth plymouth-themes
update-alternatives --set default.plymouth /usr/share/plymouth/themes/stormraven-void/stormraven-void.plymouth 2>/dev/null || ln -sf /usr/share/plymouth/themes/stormraven-void/stormraven-void.plymouth /usr/share/plymouth/themes/default.plymouth

# Update initramfs for installed Ubuntu kernel
KVER="$(ls -1 /lib/modules | sort -V | tail -n 1)"
echo "Generating Ubuntu initramfs for kernel ${KVER}..."
update-initramfs -c -k "${KVER}" || update-initramfs -u -k "${KVER}"

# Clean apt package caches to keep squashfs lean (keep apt lists so apt-cache policy works immediately!)
apt-get clean
# Chroot-only cleanup: refuse if this does not look like the StormRaven chroot.
if [ ! -d /opt/stormraven ] && [ ! -d /casper ]; then
  echo "ERROR: Refusing chroot cleanup outside a StormRaven rootfs." >&2; exit 1
fi
rm -rf /var/tmp/* /tmp/* /var/log/*.log || true
EOF

# Remove policy-rc.d and set up clean resolv.conf
$SUDO rm -f "${CHROOT_DIR}/usr/sbin/policy-rc.d"
$SUDO rm -f "${CHROOT_DIR}/etc/resolv.conf"
$SUDO tee "${CHROOT_DIR}/etc/resolv.conf" >/dev/null <<'EOF'
nameserver 10.0.2.3
nameserver 8.8.8.8
nameserver 1.1.1.1
EOF

# Unmount chroot virtual filesystems before mksquashfs
cleanup_mounts

# Shrink pass (both editions): docs/locales/apt lists are dead weight in a
# live ISO; first online apt-get update restores lists, copyright files stay.
echo "==> [5.9/7] Shrink prune (docs/locales/apt lists/build caches)..."
if true; then
  $SUDO du -sh "${CHROOT_DIR}" || true
  # Units the shared config step links unconditionally but Tiny does not
  # install: dangling wants-symlinks would log load failures at boot.
  $SUDO rm -f "${CHROOT_DIR}/etc/systemd/system/multi-user.target.wants/libvirtd.service" \
              "${CHROOT_DIR}/etc/systemd/system/multi-user.target.wants/cups.service"
  # Apt lists are kept in the full edition so apt-cache works offline-first;
  # Tiny trades that for size (first online apt-get update restores them).
  $SUDO rm -rf "${CHROOT_DIR}/var/lib/apt/lists"
  $SUDO mkdir -p "${CHROOT_DIR}/var/lib/apt/lists/partial"
  # Docs/man/info, keeping every copyright file.
  $SUDO find "${CHROOT_DIR}/usr/share/doc" -type f ! -name copyright -delete 2>/dev/null || true
  $SUDO rm -rf "${CHROOT_DIR}/usr/share/man" "${CHROOT_DIR}/usr/share/info" \
               "${CHROOT_DIR}/usr/share/lintian" "${CHROOT_DIR}/usr/share/gtk-doc" \
               "${CHROOT_DIR}/usr/share/help"
  # Locales: the live session is en_US.UTF-8 (locale-gen above); keep en*.
  if [ -d "${CHROOT_DIR}/usr/share/locale" ]; then
    $SUDO find "${CHROOT_DIR}/usr/share/locale" -mindepth 1 -maxdepth 1 \
      ! -name 'en*' ! -name 'C*' ! -name 'locale.alias' -exec rm -rf {} + 2>/dev/null || true
  fi
  # Plymouth: only our theme (already baked into the initramfs) + text fallbacks.
  if [ -d "${CHROOT_DIR}/usr/share/plymouth/themes" ]; then
    $SUDO find "${CHROOT_DIR}/usr/share/plymouth/themes" -mindepth 1 -maxdepth 1 \
      ! -name 'stormraven-void' ! -name 'details' ! -name 'text' ! -name 'default.plymouth' \
      -exec rm -rf {} + 2>/dev/null || true
  fi
  # Webapp runtime is the static export; node_modules/.next build cache only
  # land here when the export was missing and the source tree was copied.
  $SUDO rm -rf "${CHROOT_DIR}/opt/stormraven/webapp/node_modules" \
               "${CHROOT_DIR}/opt/stormraven/webapp/.next/cache"
  $SUDO find "${CHROOT_DIR}/opt/stormraven" -name __pycache__ -type d -exec rm -rf {} + 2>/dev/null || true
  $SUDO rm -rf "${CHROOT_DIR}/var/cache/apt"/* "${CHROOT_DIR}/var/cache/debconf"/*.dat-old 2>/dev/null || true
  if [ "${TINY}" = "1" ]; then
    # Tiny firmware diet: drop server/ARM/switch firmware an x86 live desktop
    # never loads (measured Dec 2026: qcom 178MB, mellanox 62MB, prestera
    # 33MB, netronome/dpaa2/qed/cxgb4/liquidio ~20MB raw). Kept: intel,
    # amdgpu/radeon, nvidia, ath10/11/12k, brcm, rtw, qca, cypress, mediatek
    # Wi-Fi, i915/xe, intel-ucode. Full edition keeps everything.
    $SUDO rm -rf "${CHROOT_DIR}/usr/lib/firmware/qcom" \
                 "${CHROOT_DIR}/usr/lib/firmware/mellanox" \
                 "${CHROOT_DIR}/usr/lib/firmware/mrvl/prestera" \
                 "${CHROOT_DIR}/usr/lib/firmware/netronome" \
                 "${CHROOT_DIR}/usr/lib/firmware/dpaa2" \
                 "${CHROOT_DIR}/usr/lib/firmware/qed" \
                 "${CHROOT_DIR}/usr/lib/firmware/cxgb4" \
                 "${CHROOT_DIR}/usr/lib/firmware/liquidio"
  fi
  $SUDO du -sh "${CHROOT_DIR}" || true
fi

echo "==> [6/7] Packing squashfs rootfs and staging kernel + initrd..."
VMLINUZ="$(ls -1 "${CHROOT_DIR}"/boot/vmlinuz-* | sort -V | tail -n 1)"
INITRD="$(ls -1 "${CHROOT_DIR}"/boot/initrd.img-* | sort -V | tail -n 1)"
$SUDO cp -f "${VMLINUZ}" "${ISO_STAGING}/casper/vmlinuz"
$SUDO cp -f "${INITRD}" "${ISO_STAGING}/casper/initrd"
$SUDO chmod 644 "${ISO_STAGING}/casper/vmlinuz" "${ISO_STAGING}/casper/initrd"

# Generate package manifest
$SUDO chroot "${CHROOT_DIR}" dpkg-query -W --showformat='${Package} ${Version}\n' > "${ISO_STAGING}/casper/filesystem.manifest"

$SUDO mksquashfs "${CHROOT_DIR}" "${ISO_STAGING}/casper/filesystem.squashfs" \
  -comp xz -b 1M -Xbcj x86 -noappend -e boot

# Provide symlink in /live as well for compatibility
ln -sf ../casper/vmlinuz "${ISO_STAGING}/live/vmlinuz"
ln -sf ../casper/initrd "${ISO_STAGING}/live/initrd"
ln -sf ../casper/filesystem.squashfs "${ISO_STAGING}/live/filesystem.squashfs"

# StormRaven GRUB theme (gfxterm): background, Geist Mono fonts, menu styling
mkdir -p "${ISO_STAGING}/boot/grub/themes"
cp -r "${REPO_ROOT}/distro/grub-theme/stormraven" "${ISO_STAGING}/boot/grub/themes/"

cat > "${ISO_STAGING}/boot/grub/grub.cfg" <<'EOF'
set default=0
set timeout=5

insmod all_video
insmod gfxterm
insmod png
set gfxmode=1920x1080,1280x720,auto
set gfxpayload=keep
terminal_input console serial
if loadfont /boot/grub/themes/stormraven/geistmono-26.pf2; then
    loadfont /boot/grub/themes/stormraven/geistmono-20.pf2
    terminal_output gfxterm serial
    set theme=/boot/grub/themes/stormraven/theme.txt
else
    terminal_output console serial
fi

menuentry "Try or Install StormRaven OS 26.04 LTS (v__STORMRAVEN_VERSION__ - Linux 7.0 HWE)" {
    echo "Rousing the raven... [Linux 7.0 HWE + 2011-2026 Firmware + Try/Install]"
    linux /casper/vmlinuz boot=casper quiet splash console=tty0 console=ttyS0,115200n8
    initrd /casper/initrd
}

menuentry "Install StormRaven OS 26.04 LTS Directly to Disk (v__STORMRAVEN_VERSION__ Installer)" {
    echo "Launching StormRaven OS Bare-Metal Disk Installer..."
    linux /casper/vmlinuz boot=casper stormraven.mode=install console=tty0 console=ttyS0,115200n8
    initrd /casper/initrd
}

menuentry "StormRaven OS 26.04 - Safe Graphics Mode (nomodeset / Legacy 2011-2026 GPUs)" {
    echo "Entering Iron Ward safe graphics fallback... [nomodeset]"
    linux /casper/vmlinuz boot=casper nomodeset console=tty0 console=ttyS0,115200n8
    initrd /casper/initrd
}

menuentry "StormRaven OS 26.04 - Boot Rescue, GParted & Forensics Mode" {
    echo "Launching Ubuntu Boot Disk Rescue & Partitioning Suite..."
    linux /casper/vmlinuz boot=casper stormraven.mode=install forensic=1 console=tty0 console=ttyS0,115200n8
    initrd /casper/initrd
}
EOF

sed -i "s/__STORMRAVEN_VERSION__/${STORMRAVEN_VERSION}/g" "${ISO_STAGING}/boot/grub/grub.cfg"
mkdir -p "${ISO_STAGING}/.disk" "${ISO_STAGING}/EFI/BOOT"
echo "StormRaven OS: Infinity Protocol v${STORMRAVEN_VERSION} (Ubuntu 26.04 LTS) - Release amd64 ($(date -u +%Y%m%d))" > "${ISO_STAGING}/.disk/info"

# Stage standalone UEFI x86_64 binaries (BOOTX64.EFI + grubx64.efi + signed shim when available) (#61)
if command -v grub-mkstandalone >/dev/null 2>&1 && [ -d /usr/lib/grub/x86_64-efi ]; then
  cat > /tmp/grub-early.cfg <<'EARLY'
search --no-floppy --set=root --file /boot/grub/grub.cfg
set prefix=($root)/boot/grub
configfile ($root)/boot/grub/grub.cfg
EARLY
  grub-mkstandalone \
    -O x86_64-efi \
    -o "${ISO_STAGING}/EFI/BOOT/grubx64.efi" \
    "boot/grub/grub.cfg=/tmp/grub-early.cfg" || true
  rm -f /tmp/grub-early.cfg
  if [ -f /usr/lib/shim/shimx64.efi.signed ]; then
    cp -f /usr/lib/shim/shimx64.efi.signed "${ISO_STAGING}/EFI/BOOT/BOOTX64.EFI"
  elif [ -f "${ISO_STAGING}/EFI/BOOT/grubx64.efi" ]; then
    cp -f "${ISO_STAGING}/EFI/BOOT/grubx64.efi" "${ISO_STAGING}/EFI/BOOT/BOOTX64.EFI"
  fi
fi
  if [ -d /usr/lib/grub/i386-efi ]; then
    grub-mkstandalone \
      -O i386-efi \
      -o "${ISO_STAGING}/EFI/BOOT/BOOTIA32.EFI" \
      "boot/grub/grub.cfg=${ISO_STAGING}/boot/grub/grub.cfg" || true
    mkdir -p "${ISO_STAGING}/EFI/boot"
    cp -f "${ISO_STAGING}/EFI/BOOT/BOOTIA32.EFI" "${ISO_STAGING}/EFI/boot/bootia32.efi" 2>/dev/null || true
    cp -f "${ISO_STAGING}/EFI/BOOT/BOOTIA32.EFI" "${ISO_STAGING}/EFI/boot/BOOTIA32.EFI" 2>/dev/null || true
  fi
cp -f "${ISO_STAGING}/boot/grub/grub.cfg" "${ISO_STAGING}/EFI/BOOT/grub.cfg"

echo "==> [7/7] Building hybrid BIOS/UEFI bootable ISO: ${OUTPUT_ISO}..."
# grub-mkrescue builds the EFI FAT image via mtools/mformat, which can fail
# with "mformat: Can't open /dev/loopN: No such file or directory" on CI
# runners where loop device nodes are missing/stale (run 49957747263, tiny).
# Ensure loop nodes exist, then retry: the failure is transient allocation,
# not staging content (the parallel ubuntu job built the same staging fine).
$SUDO modprobe loop 2>/dev/null || true
for _sr_loop in $(seq 0 15); do
  if [ ! -b "/dev/loop${_sr_loop}" ]; then
    $SUDO mknod -m 660 "/dev/loop${_sr_loop}" b 7 "${_sr_loop}" 2>/dev/null || true
  fi
done
_sr_grub_ok=0
for _sr_attempt in 1 2 3; do
  if grub-mkrescue -o "${OUTPUT_ISO}" "${ISO_STAGING}" -- -volid "STORMRAVEN_2604"; then
    _sr_grub_ok=1
    break
  fi
  echo "WARNING: grub-mkrescue attempt ${_sr_attempt} failed; retrying..." >&2
  rm -f "${OUTPUT_ISO}"
  sleep 5
done
if [ "${_sr_grub_ok}" != "1" ]; then
  echo "ERROR: grub-mkrescue failed after 3 attempts" >&2
  exit 1
fi
ISO_SHA="$(sha256sum "${OUTPUT_ISO}" | awk '{print $1}')"
echo "${ISO_SHA}  $(basename "${OUTPUT_ISO}")" > "${OUTPUT_ISO}.sha256"

# Durable Artifact Mirror & Provenance Update (Issue #95)
MIRROR_DIR="${STORMRAVEN_ARTIFACT_MIRROR_DIR:-${HOME:-/home/user}/Documents}"
if [ -d "${MIRROR_DIR}" ]; then
  echo "==> [7.5/7] Mirroring ${OUTPUT_ISO} and .sha256 sidecar to durable storage (${MIRROR_DIR})..."
  cp -f "${OUTPUT_ISO}" "${OUTPUT_ISO}.sha256" "${MIRROR_DIR}/"
fi
if [ -f "${REPO_ROOT}/distro/PROVENANCE.json" ]; then
  python3 - "${REPO_ROOT}/distro/PROVENANCE.json" "${ISO_SHA}" <<'PY' || true
import json, sys, time
prov_path, sha = sys.argv[1:3]
with open(prov_path, "r", encoding="utf-8") as f:
    data = json.load(f)
data["updatedUtc"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
data.setdefault("artifacts", {}).setdefault("ubuntu2604Iso", {})["infinityProtocolIsoSha256"] = sha
with open(prov_path, "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2)
    f.write("\n")
PY
fi

echo "==> Build complete!"
# CI runs this script via sudo, then hashes/splits as the runner user.
# Hand the ISO and sidecar back so that step can rewrite the .sha256
# (tee on a root-owned sidecar fails with exit 1: run 49923418127).
if [ -n "${SUDO_USER:-}" ] && [ "${SUDO_USER}" != "root" ]; then
  chown "${SUDO_USER}" "${OUTPUT_ISO}" "${OUTPUT_ISO}.sha256" || true
fi
df -h / || true
ls -lh "${OUTPUT_ISO}" "${OUTPUT_ISO}.sha256"
cat "${OUTPUT_ISO}.sha256"
