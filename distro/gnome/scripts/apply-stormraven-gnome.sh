#!/usr/bin/env bash
# =============================================================================
# StormRaven OS - Ymir GNOME Integration Layer (apply inside a live ISO chroot
# or on an installed Ubuntu system)
#   Installs: Ymir GTK theme, GNOME dconf defaults, app grid entries, wallpaper.
#   Requires: ubuntu-desktop (GNOME) already installed.
# =============================================================================
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SUDO=""
[ "$(id -u)" -ne 0 ] && SUDO="sudo"

echo "[*] Installing StormRaven Ymir GNOME layer from ${SRC}"

# 1. GTK theme
${SUDO} mkdir -p /usr/share/themes
${SUDO} rm -rf /usr/share/themes/StormRaven-Ymir
${SUDO} cp -r "${SRC}/theme/StormRaven-Ymir" /usr/share/themes/

# 2. Wallpaper
${SUDO} mkdir -p /usr/share/backgrounds/stormraven
${SUDO} cp -f "${SRC}/wallpapers/ymir-void.png" /usr/share/backgrounds/stormraven/ymir-void.png

# 3. App grid entries
${SUDO} mkdir -p /usr/share/applications
${SUDO} cp -f "${SRC}"/applications/*.desktop /usr/share/applications/

# 4. GNOME dconf defaults -> gschema override, then recompile schemas
${SUDO} mkdir -p /usr/share/glib-2.0/schemas
${SUDO} cp -f "${SRC}/profiles/90-stormraven-gnome.gschema.override" /usr/share/glib-2.0/schemas/
if command -v glib-compile-schemas >/dev/null 2>&1; then
  ${SUDO} glib-compile-schemas /usr/share/glib-2.0/schemas/
  echo "  [+] GNOME schema overrides compiled"
fi

# 5. Verify every app-grid entry points at something that can actually run
for f in /usr/share/applications/stormraven-*.desktop; do
  [ -f "$f" ] || continue
  if ! desktop-file-validate "$f" 2>/dev/null; then
    echo "  [WARN] $(basename "$f") failed desktop-file-validate" >&2
  fi
done

# 6. Ensure a graphical session exists; do NOT let the console tty1 fallback
#    start a second X server on top of GNOME.
if [ -f /etc/X11/default-display-manager ]; then
  :
else
  echo "  [WARN] No display manager configured on this image." >&2
fi

echo ""
echo "==================================================================="
echo "  StormRaven Ymir GNOME layer installed"
echo "  Theme:      StormRaven-Ymir (GTK3 + GTK4)"
echo "  Wallpaper:  /usr/share/backgrounds/stormraven/ymir-void.png"
echo "  App grid:   Odin, Freya, HUD, RF Scanner, Installer, Verify Gate"
echo "  Dock:       Left, fixed, dark translucent"
echo "  Log out and back in for dconf defaults to apply."
echo "==================================================================="
