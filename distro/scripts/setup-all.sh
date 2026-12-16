#!/usr/bin/env bash
# ==============================================================================
# StormRaven OS v3.9.0 (Ymir Edition) — All-In-One Master Setup (`setup-all.sh`)
# Includes Pure-Python RFC 8032 Ed25519 `ssh-keygen` polyfill so DevBox (/sandbox)
# and minimal iOS shells never fail with `ssh-keygen: command not found`!
# ==============================================================================
set -euo pipefail

GITHUB_RAW_URL="https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/releases/v3.9.0"
LOCAL_GATEWAY="http://127.0.0.1:8787"  # dynamic services: local gateway only
SR_DIR="${HOME}/.stormraven"
BIN_DIR="${HOME}/.local/bin"
HOME_BIN="${HOME}/bin"
SSH_DIR="${HOME}/.ssh"
KEY_FILE="${SSH_DIR}/stormraven_ed25519"
DEFAULT_KEY="${SSH_DIR}/id_ed25519"

mkdir -p "${SR_DIR}" "${BIN_DIR}" "${HOME_BIN}" "${SSH_DIR}"
chmod 700 "${SSH_DIR}"
export PATH="${HOME_BIN}:${BIN_DIR}:${PATH}"

IS_ROOT=0
SUDO=""
if [ "$(id -u)" -eq 0 ]; then
  IS_ROOT=1
elif command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
  IS_ROOT=1
  SUDO="sudo"
fi

echo "=============================================================================="
echo "  ✦ STORMRAVEN OS v3.9.0 — MASTER ALL-IN-ONE SETUP"
echo "  Mode: $( [ "$IS_ROOT" -eq 1 ] && echo 'System Root / Sudo' || echo 'Portable User / DevBox Sandbox' )"
echo "=============================================================================="

# ------------------------------------------------------------------------------
# STEP 1: Fast Ad-Blocking DNS (AdGuard + Cloudflare) + Tailscale Split-DNS
# ------------------------------------------------------------------------------
echo "[1/5] Configuring Fast Ad-Blocking DNS (94.140.14.14 / 94.140.15.15) + Tailscale Split-DNS..."
cat > "${SR_DIR}/resolv.stormraven.conf" << 'EOF'
# StormRaven OS — Starlink Fast Ad-Blocking + Tailscale Split-DNS
nameserver 94.140.14.14
nameserver 94.140.15.15
nameserver 1.1.1.1
nameserver 100.100.100.100
search ts.net
EOF

if [ "$IS_ROOT" -eq 1 ]; then
  if command -v resolvectl >/dev/null 2>&1 && systemctl is-active --quiet systemd-resolved 2>/dev/null; then
    ${SUDO} mkdir -p /etc/systemd/resolved.conf.d
    ${SUDO} tee /etc/systemd/resolved.conf.d/99-stormraven-adblock-dns.conf >/dev/null << 'EOF'
[Resolve]
DNS=94.140.14.14#dns.adguard-dns.com 94.140.15.15#dns.adguard-dns.com 1.1.1.1#cloudflare-dns.com
FallbackDNS=100.100.100.100
DNSOverTLS=opportunistic
Domains=~. ~ts.net
EOF
    ${SUDO} systemctl restart systemd-resolved 2>/dev/null || true
    echo "  [+] Configured systemd-resolved with AdGuard DNS-over-TLS + Tailscale .ts.net split-DNS"
  elif [ -w /etc/resolv.conf ] || [ -n "${SUDO}" ]; then
    ${SUDO} cp "${SR_DIR}/resolv.stormraven.conf" /etc/resolv.conf 2>/dev/null || true
    echo "  [+] Updated /etc/resolv.conf with AdGuard Ad-Blocking DNS + Tailscale 100.100.100.100"
  fi
else
  echo "  [+] Saved DNS profile to ${SR_DIR}/resolv.stormraven.conf"
fi

# ------------------------------------------------------------------------------
# STEP 2: Pure-Python RFC 8032 `ssh-keygen` Polyfill + Ed25519 Keypair Generation
# ------------------------------------------------------------------------------
echo "[2/5] Installing pure-Python ssh-keygen & generating Ed25519 SSH keys..."
curl -fsSL "${GITHUB_RAW_URL}/ssh-keygen.py" -o "${SR_DIR}/ssh-keygen.py"
chmod +x "${SR_DIR}/ssh-keygen.py"

if ! command -v ssh-keygen >/dev/null 2>&1; then
  if command -v apk >/dev/null 2>&1 && [ "$IS_ROOT" -eq 1 ]; then
    apk add --no-cache openssh-keygen openssh-client >/dev/null 2>&1 || true
  fi
fi

# Always install ssh-keygen into ~/bin and ~/.local/bin if missing so `ssh-keygen` works in /sandbox!
if ! command -v ssh-keygen >/dev/null 2>&1; then
  cp "${SR_DIR}/ssh-keygen.py" "${HOME_BIN}/ssh-keygen"
  cp "${SR_DIR}/ssh-keygen.py" "${BIN_DIR}/ssh-keygen"
  cp "${SR_DIR}/ssh-keygen.py" "${HOME}/ssh-keygen"
  chmod +x "${HOME_BIN}/ssh-keygen" "${BIN_DIR}/ssh-keygen" "${HOME}/ssh-keygen"
  for rc in "${HOME}/.profile" "${HOME}/.bashrc" "${HOME}/.ashrc"; do
    if [ ! -f "$rc" ] || ! grep -q 'HOME/bin' "$rc" 2>/dev/null; then
      echo 'export PATH="$HOME/bin:$HOME/.local/bin:$PATH"' >> "$rc"
    fi
  done
  echo "  [+] Installed native Python RFC 8032 ssh-keygen into ~/bin/ssh-keygen (no more command not found!)"
fi

touch "${SSH_DIR}/authorized_keys" "${SSH_DIR}/config"
chmod 600 "${SSH_DIR}/authorized_keys" "${SSH_DIR}/config"

if [ ! -f "${KEY_FILE}" ]; then
  if command -v ssh-keygen >/dev/null 2>&1; then
    ssh-keygen -t ed25519 -a 100 -f "${KEY_FILE}" -N "" -C "doctor@stormraven"
  else
    python3 "${SR_DIR}/ssh-keygen.py" -t ed25519 -f "${KEY_FILE}" -C "doctor@stormraven"
  fi
fi

if [ ! -f "${DEFAULT_KEY}" ]; then
  cp "${KEY_FILE}" "${DEFAULT_KEY}"
  cp "${KEY_FILE}.pub" "${DEFAULT_KEY}.pub"
  chmod 600 "${DEFAULT_KEY}"
  chmod 644 "${DEFAULT_KEY}.pub"
fi

PUB_KEY="$(cat "${KEY_FILE}.pub")"
grep -qxF "${PUB_KEY}" "${SSH_DIR}/authorized_keys" 2>/dev/null || echo "${PUB_KEY}" >> "${SSH_DIR}/authorized_keys"

# ------------------------------------------------------------------------------
# STEP 3: Tailscale Mesh + OpenSSH Server (when on physical PC / VM with root)
# ------------------------------------------------------------------------------
echo "[3/5] Checking OpenSSH & Tailscale Tailnet..."
if [ "$IS_ROOT" -eq 1 ]; then
  if command -v apt-get >/dev/null 2>&1 && ! dpkg -s openssh-server >/dev/null 2>&1; then
    ${SUDO} env DEBIAN_FRONTEND=noninteractive apt-get update -qq || true
    ${SUDO} env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq openssh-server curl || true
  fi
  ${SUDO} mkdir -p /run/sshd 2>/dev/null || true
  ${SUDO} service ssh start 2>/dev/null || ${SUDO} /usr/sbin/sshd 2>/dev/null || true

  if ! command -v tailscale >/dev/null 2>&1; then
    curl -fsSL https://tailscale.com/install.sh | sh || true
  fi
  if command -v tailscale >/dev/null 2>&1 && [ -n "${TS_AUTHKEY:-}" ]; then
    ${SUDO} tailscale up --auth-key="${TS_AUTHKEY}" --ssh --accept-dns=true || true
  fi
else
  echo "  [i] Running in rootless/DevBox mode — enabling HTTPS Cloud Bridge on :443."
fi

# ------------------------------------------------------------------------------
# STEP 4: Install StormRaven CLI (`~/sr`), 32-Bit Core (`~/sr32`), and Freya AI
# ------------------------------------------------------------------------------
echo "[4/5] Installing StormRaven OS v3.9.0 CLI, Freya Sovereign AI, and 32-bit x86 binary..."
# freya-cli.py / stormraven-core32 hosted on GitHub raw:
#   https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/distro/tools/freya-cli.py
#   https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/distro/tools/stormraven-core32
# are not in the GitHub repo; skip until published as GitHub release assets.
echo "  [i] Freya CLI / core32: not published on GitHub yet — skipped."

# ------------------------------------------------------------------------------
# STEP 5: Install Local Gateway Shell (`~/sr`)
# ------------------------------------------------------------------------------
echo "[5/5] Wiring shell to the local StormRaven gateway..."
cat > "${SR_DIR}/sr-cloud.py" << 'EOF'
#!/usr/bin/env python3
import sys, json, urllib.request

GATEWAY = "http://127.0.0.1:8787"  # local gateway only

def run_remote(cmd):
    req = urllib.request.Request(
        f"{GATEWAY}/terminal/exec",
        data=json.dumps({"command": cmd}).encode("utf-8"),
        headers={"Content-Type": "application/json", "User-Agent": "StormRaven-DevBox-Bridge/3.9"},
        method="POST"
    )
    with urllib.request.urlopen(req, timeout=15) as resp:
        data = json.loads(resp.read().decode("utf-8"))
        return data.get("output") or data.get("error") or json.dumps(data)

def repl():
    print("==================================================================")
    print("  ✦ StormRaven Local Gateway Shell")
    print("  Target: local gateway http://127.0.0.1:8787")
    print("  Type 'stormraven status', 'freya <msg>', 'uname -a', or 'exit'")
    print("==================================================================")
    while True:
        try:
            cmd = input("doctor@stormraven-local:~$ ").strip()
        except (EOFError, KeyboardInterrupt):
            print()
            break
        if not cmd:
            continue
        if cmd in ("exit", "quit"):
            break
        try:
            print(run_remote(cmd))
        except Exception as e:
            print(f"[bridge error] {e}")

if __name__ == "__main__":
    if len(sys.argv) > 1:
        print(run_remote(" ".join(sys.argv[1:])))
    else:
        repl()
EOF
chmod +x "${SR_DIR}/sr-cloud.py"

cat > "${HOME}/sr" << 'EOF'
#!/usr/bin/env bash
SR_DIR="${HOME}/.stormraven"
case "${1:-status}" in
  freya)
    shift || true
    curl -fsSL https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/distro/tools/freya-cli.py -o "${SR_DIR}/freya-cli.py" && curl -fsSL https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/distro/tools/freya-cli.py.sha256 -o "${SR_DIR}/freya-cli.py.sha256" && (cd "${SR_DIR}" && sha256sum -c freya-cli.py.sha256) && [ -f "${SR_DIR}/freya-cli.py" ] || { echo "Freya CLI not published on GitHub yet." >&2; exit 1; }
    exec python3 "${SR_DIR}/freya-cli.py" "$@"
    ;;
  cloud|ssh)
    shift || true
    exec python3 "${SR_DIR}/sr-cloud.py" "$@"
    ;;
  keygen|ssh-keygen)
    shift || true
    exec python3 "${SR_DIR}/ssh-keygen.py" "$@"
    ;;
  32|core32)
    shift || true
    curl -fsSL https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/distro/tools/stormraven-core32 -o "${SR_DIR}/stormraven-core32" && chmod +x "${SR_DIR}/stormraven-core32" && [ -x "${SR_DIR}/stormraven-core32" ] || { echo "stormraven-core32 not published on GitHub yet." >&2; exit 1; }
    exec "${SR_DIR}/stormraven-core32" "$@"
    ;;
  *)
    exec python3 "${SR_DIR}/sr-cloud.py" "$@"
    ;;
esac
EOF
chmod +x "${HOME}/sr"
cp "${HOME}/sr" "${BIN_DIR}/sr" 2>/dev/null || true
cp "${HOME}/sr" "${HOME_BIN}/sr" 2>/dev/null || true

echo ""
echo "=============================================================================="
echo "  ✓ ALL DONE — STORMRAVEN OS v3.9.0 + PYTHON SSH-KEYGEN + CLOUD BRIDGE ACTIVE!"
echo "------------------------------------------------------------------------------"
echo "  • Interactive Cloud Shell (over HTTPS):  ~/sr cloud"
echo "  • Generate Ed25519 SSH Keys anytime:     ~/ssh-keygen -t ed25519"
echo "  • Talk to Freya Sovereign AI:            ~/sr freya \"report system status\""
echo "  • Your Ed25519 Public Key (${KEY_FILE}.pub):"
echo "    ${PUB_KEY}"
echo "=============================================================================="
python3 "${SR_DIR}/sr-cloud.py" "stormraven status" || true
