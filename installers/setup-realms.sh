#!/usr/bin/env bash
# StormRaven OS - Ethereal Void Setup Script
# Configures the Nine Realms VFS and installs the Void Shell.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "${SCRIPT_DIR}"

if [ "$(id -u)" -ne 0 ]; then
  echo "ERROR: Please run with sudo: sudo bash setup-realms.sh" >&2
  exit 1
fi

if [ ! -f "${SCRIPT_DIR}/void-shell.py" ]; then
  echo "ERROR: void-shell.py not found next to this script (${SCRIPT_DIR})." >&2
  exit 1
fi

echo "Initializing the Ethereal Void..."

# 1. Create the VFS Structure (The Nine Realms)
REALMS=("asgard" "vanaheim" "muspelheim" "jotunheim" "svartalfheim" "midgard" "alfheim" "niflheim" "helheim")

echo "Manifesting the Nine Realms..."
for realm in "${REALMS[@]}"; do
    mkdir -p "/void/$realm"
    echo "Realm $realm established."
done

# 2. Install Void Shell
echo "Installing Void Shell..."
cp "${SCRIPT_DIR}/void-shell.py" /usr/local/bin/void-shell
chmod +x /usr/local/bin/void-shell
if [ ! -x /usr/local/bin/void-shell ]; then
  echo "ERROR: Void Shell install failed: /usr/local/bin/void-shell is not executable." >&2
  exit 1
fi
cmp -s "${SCRIPT_DIR}/void-shell.py" /usr/local/bin/void-shell || {
  echo "ERROR: Installed void-shell does not match source." >&2
  exit 1
}

# Create a symbolic link for easier access
ln -sf /usr/local/bin/void-shell /usr/bin/void-shell

echo "--------------------------------------------------"
echo "StormRaven OS Setup Complete."
echo "The Nine Realms are now mapped to /void/."
echo "You can access the kernel via: void-shell"
echo "--------------------------------------------------"
