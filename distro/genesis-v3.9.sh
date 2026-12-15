#!/usr/bin/env bash
# =============================================================================
# StormRaven OS: Infinity Protocol v3.9.0 — Automated Genesis ISO & Package Suite
# =============================================================================
# Usage (run on Ubuntu Desktop):
#   curl -fsSLO https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/scripts-current/genesis-v3.9.sh && curl -fsSLO https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/scripts-current/genesis-v3.9.sh.sha256 && sha256sum -c genesis-v3.9.sh.sha256 && sudo bash genesis-v3.9.sh
#
# Or install as a Debian package (.deb) or Ubuntu Snap (.snap):
#   curl -fsSLO https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/v3.9.0-artifacts/stormraven-os_3.9.0_amd64.deb
#   sudo dpkg -i stormraven-os_3.9.0_amd64.deb
#
#   curl -fsSLO https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/v3.9.0-artifacts/stormraven-os_3.9.0_amd64.snap
#   sudo snap install --dangerous --classic stormraven-os_3.9.0_amd64.snap
# =============================================================================
set -euo pipefail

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

VERSION="3.9.0"
ISO_FILENAME="StormRavenOS-Infinity-Protocol-v${VERSION}-amd64.iso"
REPO_URL="https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-.git"
PREBUILT_URL="https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/v3.9.0-artifacts/${ISO_FILENAME}"
PREBUILT_SHA_URL="${PREBUILT_URL}.sha256"

if [ -n "${SUDO_USER:-}" ] && [ "${SUDO_USER}" != "root" ]; then
  USER_HOME="$(getent passwd "${SUDO_USER}" | cut -d: -f6)"
else
  USER_HOME="${HOME:-/root}"
fi
OUT_DIR="${OUT_DIR:-${USER_HOME}/Downloads}"
mkdir -p "${OUT_DIR}"
OUTPUT_ISO="${OUTPUT_ISO:-${OUT_DIR}/${ISO_FILENAME}}"

echo "======================================================================="
echo " ✦ STORMRAVEN OS: INFINITY PROTOCOL v${VERSION} — GENESIS AUTOMATION"
echo "   Kernel: Linux 7.0.0-42-generic HWE · 2011-2026 Firmware & Drivers"
echo "   Boot Mode: Try or Install + Full Ubuntu Boot Disk Rescue Suite"
echo "======================================================================="
echo " Target ISO: ${OUTPUT_ISO}"
echo ""

# Clean up any leftover /tmp RAM-disk build directories from earlier runs so /tmp is never full
for mp in dev/pts dev proc sys run; do
  umount -lf "/tmp/stormraven-ubuntu-build/chroot/${mp}" 2>/dev/null || true
done
rm -rf /tmp/stormraven-ubuntu-build /tmp/stormraven-genesis-src 2>/dev/null || true

# Remove any old/duplicate StormRaven ISOs in the output folder so only v3.9.0 remains
rm -f "${OUT_DIR}"/StormRavenOS-ubuntu-24.04-amd64.iso* \
      "${OUT_DIR}"/StormRavenOS-v3.6-amd64.iso* \
      "${OUT_DIR}"/StormRavenOS-Infinity-Protocol-v3.7.0-amd64.iso* \
      "${OUT_DIR}"/StormRavenOS-Infinity-Protocol-v3.8.0-amd64.iso* 2>/dev/null || true

if [ "${FORCE_LOCAL_BUILD:-0}" != "1" ]; then
  echo "==> [Genesis 1/3] Fetching verified StormRaven OS v${VERSION} ISO..."
  if curl -fL --retry 3 -o "${OUTPUT_ISO}" "${PREBUILT_URL}" && \
     curl -fsSL -o "${OUTPUT_ISO}.sha256" "${PREBUILT_SHA_URL}"; then
    echo "==> [Genesis 2/3] Verifying SHA-256 integrity..."
    (cd "${OUT_DIR}" && sha256sum -c "${ISO_FILENAME}.sha256")
    [ -n "${SUDO_USER:-}" ] && chown "${SUDO_USER}:${SUDO_USER}" "${OUTPUT_ISO}" "${OUTPUT_ISO}.sha256" 2>/dev/null || true
    echo "==> [Genesis 3/3] StormRaven OS v${VERSION} ISO ready at:"
    echo "    ${OUTPUT_ISO}"
    echo ""
    echo "==> Checking for a connected USB drive to flash directly from terminal (bypassing Startup Disk Creator)..."
    tmp_flash="$(mktemp -d /tmp/sr-flash.XXXXXX)"
    if curl -fsSL -o "${tmp_flash}/flash-usb.sh" "https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/scripts-current/flash-usb.sh" && \
       curl -fsSL -o "${tmp_flash}/flash-usb.sh.sha256" "https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/scripts-current/flash-usb.sh.sha256" && \
       (cd "${tmp_flash}" && sha256sum -c flash-usb.sh.sha256); then
      ISO_PATH="${OUTPUT_ISO}" bash "${tmp_flash}/flash-usb.sh" || true
    fi
    assert_safe_rm_path "${tmp_flash}"
    rm -rf "${tmp_flash}"
    exit 0
  fi
  echo "==> Prebuilt download unavailable, falling back to full local Genesis build..."
fi

echo "==> [Genesis 1/4] Installing Ubuntu ISO build dependencies..."
export DEBIAN_FRONTEND=noninteractive
stormraven_preflight
apt-get update -qq
apt-get install -y -qq \
  git curl ca-certificates debootstrap squashfs-tools xorriso \
  grub-pc-bin grub-efi-amd64-bin mtools dosfstools

WORK_REPO="/var/tmp/stormraven-genesis-src"
assert_safe_rm_path "${WORK_REPO}"
rm -rf "${WORK_REPO}"
echo "==> [Genesis 2/4] Cloning StormRaven-OS-Core- into /var/tmp (disk-backed)..."
git clone --depth 1 "${REPO_URL}" "${WORK_REPO}"

echo "==> [Genesis 3/4] Running full Ubuntu 24.04 LTS (Noble) v${VERSION} ISO build in /var/tmp..."
WORK_DIR="/var/tmp/stormraven-ubuntu-build" OUTPUT_ISO="${OUTPUT_ISO}" CLEAN_BUILD=1 bash "${WORK_REPO}/distro/build-ubuntu-iso.sh"

[ -n "${SUDO_USER:-}" ] && chown "${SUDO_USER}:${SUDO_USER}" "${OUTPUT_ISO}" "${OUTPUT_ISO}.sha256" 2>/dev/null || true
assert_safe_rm_path "${WORK_REPO}"
rm -rf "${WORK_REPO}" "/var/tmp/stormraven-ubuntu-build"

echo "======================================================================="
echo " ✦ GENESIS COMPLETE: ${OUTPUT_ISO}"
echo "======================================================================="
if command -v usb-creator-gtk >/dev/null 2>&1 && [ -n "${DISPLAY:-}" ]; then
  echo "==> Launching Ubuntu Startup Disk Creator..."
  sudo -u "${SUDO_USER:-$(whoami)}" usb-creator-gtk -i "${OUTPUT_ISO}" >/dev/null 2>&1 &
fi
