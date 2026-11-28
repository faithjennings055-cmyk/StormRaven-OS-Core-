#!/usr/bin/env bash
# =============================================================================
# asc-sign-ship.sh - StormRaven OS: validate credentials, then build a signed .ipa
#
# One command instead of the guess-and-burn cycle:
#   1. validate the .p8 + Issuer ID + Key ID against Apple (fails in 2s, not 10min)
#   2. trigger the iOS signing workflow only if the credentials really work
#   3. wait for the run and download the signed artifact
#
# Usage:
#   ./asc-sign-ship.sh --check                     # creds only, no build
#   ./asc-sign-ship.sh                             # check, then build and fetch .ipa
#   ./asc-sign-ship.sh --key k.p8 --issuer <uuid> --repo owner/repo
#
# Requires: python3, openssl, curl, and gh (authenticated) for the build step.
# Credentials are never echoed. A .p8 must never be committed.
# =============================================================================
set -euo pipefail

KEY="${ASC_KEY:-}"
ISSUER="${ASC_ISSUER:-}"
KEY_ID="${ASC_KEY_ID:-}"
REPO="${GH_REPO:-faithjennings055-cmyk/StormRaven-OS-Core-}"
WORKFLOW="${WORKFLOW:-ios-sign.yml}"
CHECK_ONLY=0
OUT_DIR="${OUT_DIR:-$PWD/out}"

while [ $# -gt 0 ]; do
  case "$1" in
    --key) KEY="$2"; shift 2 ;;
    --issuer) ISSUER="$2"; shift 2 ;;
    --key-id) KEY_ID="$2"; shift 2 ;;
    --repo) REPO="$2"; shift 2 ;;
    --workflow) WORKFLOW="$2"; shift 2 ;;
    --out) OUT_DIR="$2"; shift 2 ;;
    --check) CHECK_ONLY=1; shift ;;
    -h|--help) sed -n '2,22p' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
say() { printf '%s\n' "$*"; }
die() { printf '[FAIL] %s\n' "$*" >&2; exit 1; }

# ---------------------------------------------------------------- step 1: check
say "=== 1/3  Validating App Store Connect credentials ==="
CHECK_ARGS=(--key "$KEY" --issuer "$ISSUER")
[ -n "$KEY_ID" ] && CHECK_ARGS+=(--key-id "$KEY_ID")

set +e
python3 "$HERE/asc-check.py" "${CHECK_ARGS[@]}"
STATUS=$?
set -e

case "$STATUS" in
  0) say "  [+] Credentials are good. Proceeding." ;;
  1) die "Apple rejected the key/issuer pair. Fix the credentials first - a build would fail the same way. Nothing was triggered." ;;
  2) die "Bad input (unreadable key, malformed issuer, wrong key type). Nothing was triggered." ;;
  3) die "Could not reach Apple. Network problem, nothing was triggered." ;;
  4) die "Key authenticated but the account lacks App Store Connect access. Nothing was triggered." ;;
  *) die "Credential check exited $STATUS. Nothing was triggered." ;;
esac

if [ "$CHECK_ONLY" -eq 1 ]; then
  say ""
  say "=== Done (--check) ==="
  exit 0
fi

# ---------------------------------------------------------------- step 2: build
say ""
say "=== 2/3  Triggering signed iOS build on $REPO ==="
command -v gh >/dev/null 2>&1 || die "gh CLI not found, needed only for the build step. Use --check to validate creds without it."

gh auth status >/dev/null 2>&1 || die "gh is not authenticated. Export GH_TOKEN or run 'gh auth login'. Nothing was triggered."

gh workflow run "$WORKFLOW" --repo "$REPO" \
  || die "Could not dispatch $WORKFLOW on $REPO (check the workflow name and that it has workflow_dispatch)."

sleep 5
RUN_ID=$(gh run list --repo "$REPO" --workflow "$WORKFLOW" --limit 1 --json databaseId --jq '.[0].databaseId')
[ -n "$RUN_ID" ] || die "Dispatched but could not find the run id."
say "  [*] Run $RUN_ID started. Watching..."

if ! gh run watch "$RUN_ID" --repo "$REPO" --exit-status; then
  say ""
  say "  [x] Build failed. Last 40 log lines:"
  gh run view "$RUN_ID" --repo "$REPO" --log-failed 2>/dev/null | tail -40 || true
  die "No artifact produced. The log above names the failing step."
fi

# ---------------------------------------------------------------- step 3: fetch
say ""
say "=== 3/3  Downloading signed artifact ==="
mkdir -p "$OUT_DIR"
gh run download "$RUN_ID" --repo "$REPO" --dir "$OUT_DIR"
IPA=$(find "$OUT_DIR" -name '*.ipa' -type f | head -1)
[ -n "$IPA" ] || die "Run succeeded but no .ipa was in the artifact bundle."

say "  [+] Signed .ipa: $IPA"
say "      size: $(du -h "$IPA" | cut -f1)"
if command -v unzip >/dev/null 2>&1; then
  if unzip -l "$IPA" 2>/dev/null | grep -q '_CodeSignature/CodeResources'; then
    say "      signature: embedded _CodeSignature present"
  else
    say "      signature: WARNING no _CodeSignature found, this build may be unsigned"
  fi
fi
sha256sum "$IPA" | tee "$IPA.sha256"
say ""
say "Install with Apple Configurator, or upload to TestFlight. Then revoke the key you used."
