#!/usr/bin/env bash
# =============================================================================
# make-p12.sh - combine an Apple .cer with the private key that made the CSR
#                and produce a .p12 ready for the signing workflow.
#
# Why this exists: the private key never leaves the secrets store, so the pairing
# step has to happen wherever the key is, not on someone's Mac.
#
#   ./make-p12.sh --cer StormRavenOS-Distribution.cer --out stormraven.p12
#   ./make-p12.sh --cer x.cer --out x.p12 --password-file /tmp/pw
#
# Refuses to continue if the certificate's public key does not match the key,
# which is the one mistake that produces a .p12 that looks fine and signs
# nothing.
# =============================================================================
set -euo pipefail

CER=""
OUT="stormraven.p12"
KEY_PEM=""
PASSWORD=""

while [ $# -gt 0 ]; do
  case "$1" in
    --cer) CER="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --key) KEY_PEM="$2"; shift 2 ;;
    --password) PASSWORD="$2"; shift 2 ;;
    -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

[ -n "$CER" ] || { echo "[FAIL] --cer is required" >&2; exit 2; }
[ -f "$CER" ] || { echo "[FAIL] no such file: $CER" >&2; exit 2; }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# 1. The key. Preference: explicit --key, then the secrets store.
if [ -n "$KEY_PEM" ]; then
  cp "$KEY_PEM" "$TMP/key.pem"
else
  if ! platform secrets get APPLE_CERT_KEY_PEM 2>/dev/null | base64 -d > "$TMP/key.pem"; then
    echo "[FAIL] could not read APPLE_CERT_KEY_PEM from secrets, and no --key given" >&2
    exit 2
  fi
fi
[ -s "$TMP/key.pem" ] || { echo "[FAIL] private key is empty" >&2; exit 2; }

# Apple's CSR assistant produces RSA today, but an EC key is equally valid for a
# signing certificate. Detect the type rather than assuming RSA: a hardcoded
# `openssl rsa` rejects a perfectly good EC pair, and the failure lands at the
# worst moment (after the cert is issued).
# Detect by what the key actually contains, not by its size. A P-384 or P-521
# EC key prints "Private-Key: (384 bit)" just like RSA does, so matching on the
# bit count sends EC keys down the RSA branch. Curve parameters only appear for
# EC; modulus and publicExponent only appear for RSA.
KEY_TEXT=$(openssl pkey -in "$TMP/key.pem" -noout -text 2>/dev/null || true)
if [ -z "$KEY_TEXT" ]; then
  echo "[FAIL] could not parse the private key at all" >&2; exit 2
fi
if printf '%s' "$KEY_TEXT" | grep -qE "ASN1 OID|NIST CURVE"; then
  KEY_ALG="EC"
elif printf '%s' "$KEY_TEXT" | grep -qE "modulus|publicExponent"; then
  KEY_ALG="RSA"
else
  echo "[FAIL] private key is neither RSA nor EC" >&2; exit 2
fi
echo "[+] private key: $KEY_ALG"

# 2. The certificate. Apple hands out DER; normalize to PEM either way.
if openssl x509 -in "$CER" -noout 2>/dev/null; then
  cp "$CER" "$TMP/cert.pem"
else
  openssl x509 -inform DER -in "$CER" -out "$TMP/cert.pem" 2>/dev/null \
    || { echo "[FAIL] $CER is not a PEM or DER certificate" >&2; exit 2; }
fi

# 3. The check that matters: do the public keys actually match?
# Compare the actual public keys. `-modulus` only exists for RSA, so derive the
# public key from each side and hash the DER encoding: that works identically for
# RSA and EC and does not depend on OpenSSL's version-specific output format.
KEY_PUB=$(openssl pkey -in "$TMP/key.pem" -pubout -outform DER 2>/dev/null | openssl sha256)
CERT_PUB=$(openssl x509 -in "$TMP/cert.pem" -pubkey -noout 2>/dev/null | openssl pkey -pubin -outform DER 2>/dev/null | openssl sha256)
if [ -z "$KEY_PUB" ] || [ -z "$CERT_PUB" ]; then
  echo "[FAIL] could not derive public keys to compare; refusing to bundle blind." >&2
  exit 1
fi
if [ "$KEY_PUB" != "$CERT_PUB" ]; then
  echo "[FAIL] the certificate does not match this private key." >&2
  echo "       The CSR that produced it was made with a different key." >&2
  echo "       Pairing them would give a .p12 that signs nothing." >&2
  exit 1
fi
echo "[+] certificate and private key match"

# 4. Report what we are about to hand over.
openssl x509 -in "$TMP/cert.pem" -noout -subject -issuer -dates 2>/dev/null | sed 's/^/    /'

# 5. Bundle.
if [ -z "$PASSWORD" ]; then
  PASSWORD="$(openssl rand -base64 24 | tr -d '/+=' | head -c 24)"
  echo "[+] generated a passphrase (stored by the caller, never printed here)"
fi

openssl pkcs12 -export \
  -inkey "$TMP/key.pem" \
  -in "$TMP/cert.pem" \
  -name "StormRaven OS" \
  -out "$OUT" \
  -passout "pass:$PASSWORD" 2>/dev/null \
  || { echo "[FAIL] openssl pkcs12 failed" >&2; exit 1; }

chmod 600 "$OUT"
echo "[+] wrote $OUT ($(stat -c %s "$OUT") bytes)"
echo "$PASSWORD" > "${OUT}.passphrase"
chmod 600 "${OUT}.passphrase"
echo "[+] passphrase in ${OUT}.passphrase (mode 600) - move both somewhere durable"
echo ""
echo "Next:"
echo "  base64 -w0 $OUT > $OUT.b64"
echo "  # then store $OUT.b64 as APPLE_P12_BASE64 and the passphrase as APPLE_P12_PASSWORD"
