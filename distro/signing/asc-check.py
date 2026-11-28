#!/usr/bin/env python3
"""
asc-check.py - StormRaven OS: App Store Connect credential validator.

Signs a real ES256 JWT with your .p8 and calls Apple, so you learn whether a
credential pair actually works in about 2 seconds instead of burning a CI run.

Usage:
  python3 asc-check.py --key AuthKey_XXXX.p8 --issuer <uuid> [--key-id XXXX]
  python3 asc-check.py --key AuthKey_XXXX.p8 --issuer <uuid> --verbose
  ASC_KEY=./k.p8 ASC_ISSUER=<uuid> python3 asc-check.py

Exit codes:
  0  credentials valid, Apple returned 200
  1  Apple rejected the credentials (401 NOT_AUTHORIZED)
  2  bad input: unreadable key, malformed issuer, key is not P-256
  3  network/transport problem reaching Apple
  4  authenticated but account has no App Store Connect access (403)

The key id is read from the filename (AuthKey_<KID>.p8) when not passed.
No credential is ever printed. Never commit a .p8.
"""
import argparse
import base64
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.request

API = "https://api.appstoreconnect.apple.com/v1/apps?limit=1"
UUID_RE = re.compile(r"^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$")
KID_RE = re.compile(r"AuthKey_([A-Z0-9]{10})\.p8$")


def b64u(raw: bytes) -> str:
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode()


def der_to_raw(der: bytes) -> bytes:
    """Convert an ECDSA DER signature to the raw r||s form JWT needs."""
    if der[0] != 0x30:
        raise ValueError("not a DER SEQUENCE")
    idx = 2
    if der[1] & 0x80:
        idx = 2 + (der[1] & 0x7F)
    if der[idx] != 0x02:
        raise ValueError("missing r INTEGER")
    rlen = der[idx + 1]
    r = der[idx + 2: idx + 2 + rlen]
    idx = idx + 2 + rlen
    if der[idx] != 0x02:
        raise ValueError("missing s INTEGER")
    slen = der[idx + 1]
    s = der[idx + 2: idx + 2 + slen]
    return (
        r.lstrip(b"\x00").rjust(32, b"\x00")
        + s.lstrip(b"\x00").rjust(32, b"\x00")
    )


def make_token(key_path: str, issuer: str, kid: str) -> str:
    now = int(time.time())
    header = b64u(json.dumps({"alg": "ES256", "kid": kid, "typ": "JWT"},
                             separators=(",", ":")).encode())
    payload = b64u(json.dumps({"iss": issuer, "iat": now, "exp": now + 600,
                               "aud": "appstoreconnect-v1"},
                              separators=(",", ":")).encode())
    signing_input = f"{header}.{payload}".encode()
    proc = subprocess.run(
        ["openssl", "dgst", "-sha256", "-sign", key_path],
        input=signing_input, capture_output=True)
    if proc.returncode != 0:
        raise ValueError(proc.stderr.decode(errors="replace").strip() or "openssl signing failed")
    return f"{header}.{payload}." + b64u(der_to_raw(proc.stdout))


def validate_key(key_path: str) -> None:
    if not os.path.isfile(key_path):
        sys.exit(f"[FAIL] key file not found: {key_path}")
    with open(key_path, "rb") as fh:
        head = fh.readline().decode(errors="replace").strip()
    if head != "-----BEGIN PRIVATE KEY-----":
        sys.exit(f"[FAIL] {key_path} is not a PKCS#8 private key (first line: {head!r}). "
                 "A .p8 must start with BEGIN PRIVATE KEY.")
    check = subprocess.run(
        ["openssl", "pkey", "-in", key_path, "-noout", "-text"],
        capture_output=True, text=True)
    if check.returncode != 0:
        sys.exit(f"[FAIL] openssl cannot parse {key_path}: {check.stderr.strip()}")
    blob = check.stdout
    if "ASN1 OID: prime256v1" not in blob and "NIST CURVE: P-256" not in blob:
        sys.exit("[FAIL] this key is not an EC P-256 key, Apple requires ES256/P-256.")


def probe(token: str, verbose: bool):
    req = urllib.request.Request(API, headers={"Authorization": f"Bearer {token}"})
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            body = resp.read().decode(errors="replace")
            return resp.status, body
    except urllib.error.HTTPError as err:
        return err.code, err.read().decode(errors="replace")
    except Exception as err:  # transport
        return None, str(err)


def main() -> int:
    ap = argparse.ArgumentParser(description="Validate App Store Connect API credentials")
    ap.add_argument("--key", default=os.environ.get("ASC_KEY"), help="path to AuthKey_XXXX.p8")
    ap.add_argument("--issuer", default=os.environ.get("ASC_ISSUER"), help="Issuer ID (UUID at top of Integrations)")
    ap.add_argument("--key-id", default=os.environ.get("ASC_KEY_ID"), help="Key ID (defaults from filename)")
    ap.add_argument("--verbose", action="store_true", help="print Apple's raw response body")
    args = ap.parse_args()

    if not args.key:
        print("usage: asc-check.py --key AuthKey_XXXX.p8 --issuer <uuid>", file=sys.stderr)
        return 2
    if not args.issuer:
        print("[FAIL] no --issuer given. It is the UUID above the key list on App Store Connect > "
              "Users and Access > Integrations.", file=sys.stderr)
        return 2
    if not UUID_RE.match(args.issuer.strip()):
        print(f"[FAIL] issuer {args.issuer!r} is not a UUID. Copy the value printed above the "
              "key list, not the key's own ID.", file=sys.stderr)
        return 2

    if not os.path.isfile(args.key):
        print(f"[FAIL] key file not found: {args.key}", file=sys.stderr)
        return 2

    kid = args.key_id
    if not kid:
        m = KID_RE.search(os.path.basename(args.key))
        kid = m.group(1) if m else None
    if not kid:
        print("[FAIL] cannot determine Key ID. Rename the file AuthKey_<KEYID>.p8 or pass --key-id.",
              file=sys.stderr)
        return 2

    issuer = args.issuer.strip()
    validate_key(args.key)

    print(f"[*] Key file   : {os.path.basename(args.key)} (EC P-256, parses cleanly)")
    print(f"[*] Key ID     : {kid}")
    print(f"[*] Issuer ID  : {issuer}")
    print("[*] Signing ES256 JWT and calling api.appstoreconnect.apple.com ...")

    try:
        token = make_token(args.key, issuer, kid)
    except ValueError as err:
        print(f"[FAIL] could not sign the JWT: {err}", file=sys.stderr)
        return 2

    status, body = probe(token, args.verbose)
    if status is None:
        print(f"[FAIL] network problem reaching Apple: {body}", file=sys.stderr)
        return 3

    if status == 200:
        print("[PASS] Apple accepted the credential pair. This key can sign and manage builds.")
        return 0
    if status == 401:
        print("[FAIL] 401 NOT_AUTHORIZED - Apple rejected this key and Issuer ID as a pair.")
        print("       Check, in order:")
        print("         1. Integrations -> does this key row say Active? Revoked/Expired = dead key.")
        print("         2. Role must be Admin or App Manager.")
        print("         3. Issuer ID is the UUID ABOVE the key list, not from the key's row.")
        if args.verbose:
            print(body)
        return 1
    if status == 403:
        print("[WARN] 403 - the key authenticated but this account has no App Store Connect access.")
        if args.verbose:
            print(body)
        return 4
    print(f"[FAIL] unexpected HTTP {status} from Apple.", file=sys.stderr)
    if args.verbose:
        print(body)
    return 1


if __name__ == "__main__":
    sys.exit(main())
