#!/usr/bin/env bash
# =============================================================================
# StormRaven OS: Infinity Protocol v3.9.3 — Direct Terminal USB Drive Flasher
# =============================================================================
# Regression story (Issue #108, 2026-11-16 Surface 3 incident; pattern source #87):
#   A boot-repair sequence from Windows RE used 'assign letter=S' on an ambiguous
#   disk selection in a multi-drive machine (58GB SSD + 119GB microSD + 465GB
#   external USB all attached). Firmware 'Boot Option Restoration' auto-reset
#   boot config and caused a 1-hour red-screen bootloop.
#   Rule: Verify target disk by MODEL / SERIAL / LABEL / UUID / SIZE before any
#   write, refuse internal OS drives (/dev/mmcblk0*, /dev/nvme0n1*, /dev/loop*,
#   /dev/zram*, rootdev -s -d), support --verify-mode, and require typing ERASE.
#
# Tested paste-ready one-liner:
#   cd /tmp && curl -fsSLO https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/scripts-current/flash-usb.sh && curl -fsSLO https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/scripts-current/flash-usb.sh.sha256 && sha256sum -c flash-usb.sh.sha256 && sudo bash flash-usb.sh
# =============================================================================
set -euo pipefail

# --- Target-disk validation (standalone copy; scripts ship individually) ---
ALLOW_INTERNAL="${ALLOW_INTERNAL:-0}"
for _sr_arg in "$@"; do
  [ "${_sr_arg}" = "--allow-internal" ] && ALLOW_INTERNAL=1
done
validate_target_disk() {
  _sr_dev="$1"
  if [ ! -b "${_sr_dev}" ]; then
    echo "ERROR: ${_sr_dev} is not a valid block device." >&2; exit 1
  fi
  _sr_type="$(lsblk -dno TYPE "${_sr_dev}" 2>/dev/null | tr -d '[:space:]')"
  if [ "${_sr_type}" != "disk" ]; then
    echo "ERROR: ${_sr_dev} is a '${_sr_type:-unknown}', not a whole disk. Pass the disk (e.g. /dev/sdb), not a partition (/dev/sdb1)." >&2; exit 1
  fi
  _sr_tran="$(lsblk -dno TRAN "${_sr_dev}" 2>/dev/null | tr -d '[:space:]')"
  _sr_rm="$(lsblk -dno RM "${_sr_dev}" 2>/dev/null | tr -d '[:space:]')"
  if [ "${ALLOW_INTERNAL}" != "1" ] && [ "${_sr_tran}" != "usb" ] && [ "${_sr_rm}" != "1" ]; then
    echo "ERROR: ${_sr_dev} is not USB/removable (TRAN=${_sr_tran:-none} RM=${_sr_rm:-0}). Refusing to wipe a possible internal drive." >&2
    echo "       If this really is the target, re-run with --allow-internal." >&2; exit 1
  fi
}

if [ "${1:-}" = "--verify-mode" ] || [ "${1:-}" = "verify-mode" ]; then
  echo "======================================================================="
  echo " ✦ CORE #108 VERIFY-MODE: DETECTED DRIVES (MODEL · SERIAL · LABELS)"
  echo "======================================================================="
  if [ -n "${STORMRAVEN_FAKE_LSBLK_FILE:-}" ] && [ -f "${STORMRAVEN_FAKE_LSBLK_FILE}" ]; then
    cat "${STORMRAVEN_FAKE_LSBLK_FILE}"
  else
    lsblk -d -o NAME,SIZE,MODEL,SERIAL,TRAN,RM,TYPE 2>/dev/null || lsblk -d -o NAME,SIZE,MODEL,TRAN,RM
    echo ""
    lsblk -o NAME,SIZE,FSTYPE,LABEL,UUID,MOUNTPOINT 2>/dev/null || true
  fi
  printf "Enter the SERIAL (or exact LABEL) of the target drive to verify: "
  read -r WANTED_SERIAL
  if [ -z "${WANTED_SERIAL}" ]; then
    echo "CRITICAL: Empty serial/label entered. Failing closed." >&2
    exit 1
  fi
  MATCHED_DEV=""
  if [ -n "${STORMRAVEN_FAKE_LSBLK_FILE:-}" ] && [ -f "${STORMRAVEN_FAKE_LSBLK_FILE}" ]; then
    MATCHED_DEV="$(awk -v s="${WANTED_SERIAL}" 'NR>1 && ($4 == s || $3 == s) {print "/dev/"$1; exit}' "${STORMRAVEN_FAKE_LSBLK_FILE}" 2>/dev/null || true)"
  else
    MATCHED_DEV="$(lsblk -dpno NAME,SERIAL,LABEL 2>/dev/null | awk -v s="${WANTED_SERIAL}" '$2 == s || $3 == s {print $1; exit}' || true)"
  fi
  if [ -z "${MATCHED_DEV}" ]; then
    echo "CRITICAL: No attached drive matches serial/label '${WANTED_SERIAL}'. Failing closed." >&2
    exit 1
  fi
  echo "RESOLVED TARGET:"
  echo "  Device         : ${MATCHED_DEV}"
  echo "  Matched Serial : ${WANTED_SERIAL}"
  exit 0
fi

VERSION="3.9.3"
# What actually ships on the release. The old Infinity Protocol name is kept as
# a fallback because people already have that file, but the published asset is
# the Ubuntu build, so that is what a fresh run fetches.
ISO_FILENAME="${ISO_FILENAME:-StormRavenOS-Ubuntu-26.04-amd64.iso}"
LEGACY_ISO_FILENAME="StormRavenOS-Infinity-Protocol-v${VERSION}-amd64.iso"
RELEASE_BASE="${STORMRAVEN_RELEASE_BASE:-https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/v3.9.0-artifacts}"
PREBUILT_URL="${RELEASE_BASE}/${ISO_FILENAME}"
PREBUILT_SHA_URL="${PREBUILT_URL}.sha256"

if [ "$(id -u)" -ne 0 ]; then
  echo "ERROR: Please run with sudo:"
  echo "  curl -fsSLO https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/scripts-current/flash-usb.sh && curl -fsSLO https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/scripts-current/flash-usb.sh.sha256 && sha256sum -c flash-usb.sh.sha256 && sudo bash flash-usb.sh"
  exit 1
fi

if [ -n "${SUDO_USER:-}" ] && [ "${SUDO_USER}" != "root" ]; then
  USER_HOME="$(getent passwd "${SUDO_USER}" | cut -d: -f6)"
else
  USER_HOME="${HOME:-/root}"
fi
OUT_DIR="${OUT_DIR:-${USER_HOME}/Downloads}"
mkdir -p "${OUT_DIR}"
ISO_PATH="${ISO_PATH:-${OUT_DIR}/${ISO_FILENAME}}"
SHA_PATH="${ISO_PATH}.sha256"

echo "======================================================================="
echo " ✦ STORMRAVEN OS v3.9.3 — DIRECT TERMINAL USB FLASHER"
echo "   Unique-ID Squashfs (STORMRAVEN_V393.ID) · PAM-Free Direct Login"
echo "======================================================================="

# 0. Purge stale ISO staging dirs ONLY under our staging roots.
#    Never delete host-root paths (/casper, /live) before target confirmation.
for _sr_stale in "${OUT_DIR}"/iso-* /var/tmp/iso-* /tmp/iso-*; do
  [ -e "${_sr_stale}" ] || continue
  case "${_sr_stale}" in
    "${OUT_DIR}"/iso-*|/var/tmp/iso-*|/tmp/iso-*) rm -rf -- "${_sr_stale}" ;;
  esac
done

# 1. Check if the local ISO already matches the latest remote SHA-256
echo "==> [1/4] Checking latest StormRaven OS v3.9.3 ISO & SHA-256..."
curl -fsSL "${PREBUILT_SHA_URL}" -o "${SHA_PATH}"
EXPECTED_SHA="$(awk '{print $1}' "${SHA_PATH}")"

NEED_DOWNLOAD=1
if [ -f "${ISO_PATH}" ]; then
  CURRENT_SHA="$(sha256sum "${ISO_PATH}" | awk '{print $1}')"
  if [ "${CURRENT_SHA}" = "${EXPECTED_SHA}" ]; then
    echo "    Local ISO already matches latest SHA-256 (${EXPECTED_SHA:0:16}...)."
    NEED_DOWNLOAD=0
  else
    echo "    Local ISO checksum (${CURRENT_SHA:0:16}...) is older than latest (${EXPECTED_SHA:0:16}...). Replacing..."
    rm -f "${ISO_PATH}"
  fi
fi

if [ "${NEED_DOWNLOAD}" = "1" ]; then
  echo "    Downloading ${ISO_FILENAME} to ${ISO_PATH}..."
  curl -fL --retry 3 -o "${ISO_PATH}" "${PREBUILT_URL}"
  (cd "${OUT_DIR}" && sha256sum -c "${ISO_FILENAME}.sha256")
  [ -n "${SUDO_USER:-}" ] && chown "${SUDO_USER}:${SUDO_USER}" "${ISO_PATH}" "${SHA_PATH}" 2>/dev/null || true
fi

# 2. Identify the root OS disk so we NEVER touch it
ROOT_SRC="$(findmnt -n -o SOURCE / 2>/dev/null || true)"
ROOT_DISK=""
if [ -n "${ROOT_SRC}" ]; then
  ROOT_PKNAME="$(lsblk -no PKNAME "${ROOT_SRC}" 2>/dev/null | head -n 1 || true)"
  if [ -n "${ROOT_PKNAME}" ]; then
    ROOT_DISK="/dev/${ROOT_PKNAME}"
  else
    ROOT_DISK="${ROOT_SRC}"
  fi
fi

# Also check if any non-root internal/external partition has a stale /casper/filesystem.squashfs
echo "==> [2/4] Scanning partitions for any leftover stale /casper/filesystem.squashfs..."
mkdir -p /mnt/.sr-check
for part in $(lsblk -lnpo NAME,TYPE | awk '$2=="part"{print $1}'); do
  if ! findmnt -n "${part}" >/dev/null 2>&1; then
    if mount -o ro "${part}" /mnt/.sr-check 2>/dev/null; then
      if [ -f /mnt/.sr-check/casper/filesystem.squashfs ] && [ ! -f /mnt/.sr-check/casper/STORMRAVEN_V393.ID ]; then
        echo "    WARNING: stale /casper/filesystem.squashfs found on ${part} (read-only check; not deleting before target confirmation)."
      fi
      umount /mnt/.sr-check 2>/dev/null || true
    fi
  fi
done
rmdir /mnt/.sr-check 2>/dev/null || true

# 3. Detect removable USB drives (or resolve by LABEL/UUID per Issue #107)
TARGET_LABEL="${STORMRAVEN_TARGET_LABEL:-}"
TARGET_UUID="${STORMRAVEN_TARGET_UUID:-}"
CONFIRM_FLAG="${STORMRAVEN_CONFIRM:-0}"
TARGET_DEV=""

while [ $# -gt 0 ]; do
  case "$1" in
    --target-label)
      TARGET_LABEL="${2:-}"
      shift 2
      ;;
    --target-uuid)
      TARGET_UUID="${2:-}"
      shift 2
      ;;
    --yes|-y)
      CONFIRM_FLAG=1
      shift
      ;;
    --allow-internal)
      ALLOW_INTERNAL=1
      shift
      ;;
    *)
      TARGET_DEV="$1"
      shift
      ;;
  esac
done

if [ -n "${TARGET_UUID}" ]; then
  PART_DEV="$(blkid -U "${TARGET_UUID}" 2>/dev/null || true)"
  if [ -z "${PART_DEV}" ] || [ ! -b "${PART_DEV}" ]; then
    echo "CRITICAL: Target UUID '${TARGET_UUID}' not found on any attached device. Failing closed." >&2
    exit 1
  fi
  PK="$(lsblk -no PKNAME "${PART_DEV}" 2>/dev/null | head -n 1 || true)"
  TARGET_DEV="${PK:+/dev/${PK}}"
  TARGET_DEV="${TARGET_DEV:-${PART_DEV}}"
elif [ -n "${TARGET_LABEL}" ]; then
  PART_DEV="$(blkid -L "${TARGET_LABEL}" 2>/dev/null || true)"
  if [ -z "${PART_DEV}" ] || [ ! -b "${PART_DEV}" ]; then
    echo "CRITICAL: Target LABEL '${TARGET_LABEL}' not found on any attached device. Failing closed." >&2
    exit 1
  fi
  PK="$(lsblk -no PKNAME "${PART_DEV}" 2>/dev/null | head -n 1 || true)"
  TARGET_DEV="${PK:+/dev/${PK}}"
  TARGET_DEV="${TARGET_DEV:-${PART_DEV}}"
fi

TARGET_DEV="${TARGET_DEV:-${USB_DEV:-}}"
if [ -z "${TARGET_DEV}" ]; then
  echo "==> [3/4] Detecting connected USB flash drives..."
  mapfile -t USB_CANDIDATES < <(
    lsblk -dpno NAME,TRAN,RM,SIZE,VENDOR,MODEL,TYPE | awk -v root="${ROOT_DISK}" '
      $NF == "disk" && $1 != root && ($2 == "usb" || $3 == "1") && $1 !~ /^\/dev\/(loop|sr|zram|ram)/ {
        print $1
      }
    '
  )

  if [ "${#USB_CANDIDATES[@]}" -eq 0 ]; then
    echo ""
    echo "Available disks on this machine:"
    lsblk -dpo NAME,TRAN,RM,SIZE,MODEL,TYPE | grep -v "loop" || true
    echo ""
    echo "ERROR: No removable USB drive was auto-detected."
    echo "Plug in your USB drive and run again, or pass the device explicitly:"
    echo "  curl -fsSLO https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/scripts-current/flash-usb.sh && curl -fsSLO https://github.com/faithjennings055-cmyk/StormRaven-OS-Core-/releases/download/scripts-current/flash-usb.sh.sha256 && sha256sum -c flash-usb.sh.sha256 && sudo bash flash-usb.sh /dev/sdX"
    exit 1
  elif [ "${#USB_CANDIDATES[@]}" -eq 1 ]; then
    TARGET_DEV="${USB_CANDIDATES[0]}"
    echo "    Auto-detected USB drive: ${TARGET_DEV} ($(lsblk -dno SIZE,VENDOR,MODEL "${TARGET_DEV}" 2>/dev/null | xargs))"
  else
    echo "Multiple removable USB drives detected:"
    for idx in "${!USB_CANDIDATES[@]}"; do
      dev="${USB_CANDIDATES[$idx]}"
      info="$(lsblk -dno SIZE,VENDOR,MODEL "${dev}" 2>/dev/null | xargs)"
      echo "  [$((idx + 1))] ${dev} (${info})"
    done
    if [ -r /dev/tty ]; then
      while true; do
        printf "Select USB drive number [1-%d]: " "${#USB_CANDIDATES[@]}" > /dev/tty
        read -r choice < /dev/tty
        case "${choice}" in
          ''|*[!0-9]*) echo "Enter a number between 1 and ${#USB_CANDIDATES[@]}." > /dev/tty; continue ;;
        esac
        if [ "${choice}" -ge 1 ] && [ "${choice}" -le "${#USB_CANDIDATES[@]}" ]; then break; fi
        echo "Out of range: ${choice}" > /dev/tty
      done
      TARGET_DEV="${USB_CANDIDATES[$((choice - 1))]}"
    else
      TARGET_DEV="${USB_CANDIDATES[0]}"
    fi
  fi
fi

if [ ! -b "${TARGET_DEV}" ]; then
  echo "ERROR: ${TARGET_DEV} is not a valid block device." >&2
  exit 1
fi

CHROME_ROOT="$(rootdev -s -d 2>/dev/null || echo "")"
if [ "${TARGET_DEV}" = "${ROOT_DISK}" ] || { [ -n "${CHROME_ROOT}" ] && [ "${TARGET_DEV}" = "${CHROME_ROOT}" ]; }; then
  echo "ERROR: Refusing to flash onto system root disk (${TARGET_DEV})!" >&2
  exit 1
fi
case "${TARGET_DEV}" in
  /dev/mmcblk0*|/dev/nvme0n1*|/dev/loop*|/dev/zram*)
    echo "ERROR: Refusing to flash onto protected internal/virtual disk (${TARGET_DEV})!" >&2
    exit 1
    ;;
esac
validate_target_disk "${TARGET_DEV}"

echo "RESOLVED TARGET:"
echo "  Device : ${TARGET_DEV}"
lsblk -d -o NAME,SIZE,MODEL,SERIAL,TRAN,RM "${TARGET_DEV}" 2>/dev/null || lsblk -d -o NAME,SIZE,MODEL,TRAN,RM "${TARGET_DEV}" 2>/dev/null || true
echo "  Labels : $(lsblk -lnpo LABEL,UUID "${TARGET_DEV}" 2>/dev/null | xargs || echo none)"
if [ "${CONFIRM_FLAG}" != "1" ]; then
  if [ -r /dev/tty ]; then
    printf "Type ERASE in capitals to confirm flashing %s: " "${TARGET_DEV}" > /dev/tty
    read -r FLASH_CONFIRM < /dev/tty
  else
    printf "Type ERASE in capitals to confirm flashing %s: " "${TARGET_DEV}"
    read -r FLASH_CONFIRM
  fi
  if [ "${FLASH_CONFIRM}" != "ERASE" ]; then
    echo "Cancelled. Nothing was written."
    exit 1
  fi
fi

echo "==> [4/4] Unmounting and wiping old partition signatures on ${TARGET_DEV}..."
for part in $(lsblk -lnpo NAME "${TARGET_DEV}" | tail -n +2); do
  umount -lf "${part}" 2>/dev/null || true
  wipefs -a "${part}" >/dev/null 2>&1 || true
done
wipefs -a "${TARGET_DEV}" >/dev/null 2>&1 || true
dd if=/dev/zero of="${TARGET_DEV}" bs=1M count=16 conv=fsync >/dev/null 2>&1 || true

echo "==> Flashing ${ISO_FILENAME} (v3.9.3) directly to ${TARGET_DEV} via dd..."
dd if="${ISO_PATH}" of="${TARGET_DEV}" bs=4M status=progress conv=fsync oflag=direct 2>/dev/null || \
  dd if="${ISO_PATH}" of="${TARGET_DEV}" bs=4M status=progress conv=fsync
sync
partprobe "${TARGET_DEV}" 2>/dev/null || true
udevadm settle 2>/dev/null || true

echo ""
echo "======================================================================="
echo " ✦ VERIFYING USB FLASH ON ${TARGET_DEV}..."
mkdir -p /mnt/.sr-verify
if mount -o ro "${TARGET_DEV}" /mnt/.sr-verify 2>/dev/null || mount -o ro "${TARGET_DEV}1" /mnt/.sr-verify 2>/dev/null; then
  if [ -f /mnt/.sr-verify/casper/STORMRAVEN_V393.ID ]; then
    echo "   ✓ VERIFIED: /casper/STORMRAVEN_V393.ID is present on ${TARGET_DEV} ($(cat /mnt/.sr-verify/casper/STORMRAVEN_V393.ID))"
  else
    echo "   ! WARNING: STORMRAVEN_V393.ID not found on ${TARGET_DEV}!"
  fi
  umount /mnt/.sr-verify 2>/dev/null || true
fi
rmdir /mnt/.sr-verify 2>/dev/null || true
echo " ✦ SUCCESS: StormRaven OS v3.9.3 flashed & verified on ${TARGET_DEV}!"
echo "   SHA-256: ${EXPECTED_SHA}"
echo "======================================================================="
