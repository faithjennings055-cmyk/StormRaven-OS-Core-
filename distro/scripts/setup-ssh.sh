#!/usr/bin/env bash
# ==============================================================================
# StormRaven OS v3.9.0 (Ymir Edition) — Hardened OpenSSH Setup & Key Bootstrap
# Includes pure-Python RFC 8032 Ed25519 keygen fallback for DevBox (/sandbox)
# ==============================================================================
set -euo pipefail

GITHUB_RAW_URL="https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/releases/v3.9.0"
SSH_PORT="${STORMRAVEN_SSH_PORT:-22}"
KEY_NAME="${STORMRAVEN_SSH_KEY:-stormraven_ed25519}"
SSH_DIR="${HOME}/.ssh"
KEY_PATH="${SSH_DIR}/${KEY_NAME}"
HOME_BIN="${HOME}/bin"

mkdir -p "${SSH_DIR}" "${HOME_BIN}" "${HOME}/.stormraven"
chmod 700 "${SSH_DIR}"
touch "${SSH_DIR}/authorized_keys"
chmod 600 "${SSH_DIR}/authorized_keys"
export PATH="${HOME_BIN}:${HOME}/.local/bin:${PATH}"

echo "[*] StormRaven OS Hardened SSH Bootstrap (v3.9.0-Ymir)"

# Install pure-Python RFC 8032 ssh-keygen polyfill if ssh-keygen binary is missing
if ! command -v ssh-keygen >/dev/null 2>&1; then
  echo "[*] ssh-keygen binary not found — installing pure-Python RFC 8032 Ed25519 ssh-keygen..."
  curl -fsSL "${GITHUB_RAW_URL}/ssh-keygen.py" -o "${HOME_BIN}/ssh-keygen"
  chmod +x "${HOME_BIN}/ssh-keygen"
  cp "${HOME_BIN}/ssh-keygen" "${HOME}/ssh-keygen"
fi

if [ ! -f "${KEY_PATH}" ]; then
  echo "[*] Generating Ed25519 SSH keypair (${KEY_PATH})..."
  ssh-keygen -t ed25519 -a 100 -f "${KEY_PATH}" -N "" -C "doctor@stormraven"
else
  echo "[=] Existing Ed25519 keypair found at ${KEY_PATH}"
fi

if [ ! -f "${SSH_DIR}/id_ed25519" ]; then
  cp "${KEY_PATH}" "${SSH_DIR}/id_ed25519"
  cp "${KEY_PATH}.pub" "${SSH_DIR}/id_ed25519.pub"
  chmod 600 "${SSH_DIR}/id_ed25519"
  chmod 644 "${SSH_DIR}/id_ed25519.pub"
fi

PUB_KEY_CONTENT="$(cat "${KEY_PATH}.pub")"
if ! grep -qxF "${PUB_KEY_CONTENT}" "${SSH_DIR}/authorized_keys" 2>/dev/null; then
  echo "${PUB_KEY_CONTENT}" >> "${SSH_DIR}/authorized_keys"
fi

echo ""
echo "=============================================================================="
echo "  ✓ StormRaven OS SSH Ready"
echo "  Private Key: ${KEY_PATH} (and ~/.ssh/id_ed25519)"
echo "  Public Key:  ${PUB_KEY_CONTENT}"
echo "=============================================================================="
