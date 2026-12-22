#!/usr/bin/env bash
# =============================================================================
# StormRaven OS — export every agent's build to one place, in one command
# =============================================================================
# Problem: builds live in several agents' computers. Collecting them by hand
# means opening each one, finding the file, downloading it, remembering to hash
# it. That is how duplicates and half-finished uploads happen.
#
# This reads a manifest, pulls every listed artifact into one staging folder,
# checks each against its sidecar (or records the hash it actually got), then
# publishes the lot to one GitHub release with a manifest file.
#
# Usage:
#   ./export-all-builds.sh --manifest builds.manifest --tag builds-2026-11-28
#   ./export-all-builds.sh --manifest builds.manifest --tag builds --dry-run
#
# Manifest format, one artifact per line, # for comments:
#   <name>  <url>  [sha256]
#
# The name is what it is called after download. If a sha256 is given it is
# enforced: a mismatch stops the export rather than publishing a corrupt file.
# =============================================================================
set -euo pipefail

MANIFEST=""
TAG=""
DRY_RUN=0
REPO="${STORMRAVEN_REPO:-faithjennings055-cmyk/StormRaven-OS-Core-}"
STAGE="${STAGE_DIR:-$PWD/export-staging}"
MAX_BYTES=$((1900 * 1024 * 1024))   # GitHub's per-asset ceiling is 2 GiB

while [ $# -gt 0 ]; do
  case "$1" in
    --manifest) MANIFEST="${2:-}"; shift 2 ;;
    --tag)      TAG="${2:-}"; shift 2 ;;
    --repo)     REPO="${2:-}"; shift 2 ;;
    --stage)    STAGE="${2:-}"; shift 2 ;;
    --dry-run)  DRY_RUN=1; shift ;;
    -h|--help)  sed -n '2,26p' "$0"; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 64 ;;
  esac
done

die() { echo "[FAIL] $*" >&2; exit 1; }
[ -n "$MANIFEST" ] || die "--manifest is required"
[ -r "$MANIFEST" ] || die "cannot read $MANIFEST"
[ -n "$TAG" ] || die "--tag is required"

mkdir -p "$STAGE"
MANIFEST_OUT="$STAGE/BUILDS-MANIFEST.txt"
: > "$MANIFEST_OUT"
{
  echo "# StormRaven OS build export"
  echo "# generated $(date -u +%Y-%m-%dT%H:%M:%SZ) by export-all-builds.sh"
  echo "#"
  echo "# name | bytes | sha256 | source"
} >> "$MANIFEST_OUT"

count=0
fail=0

while read -r name url want _rest; do
  case "$name" in ''|\#*) continue ;; esac
  [ -n "$url" ] || { echo "[skip] $name has no url"; continue; }

  echo "[get]  $name"
  dest="$STAGE/$name"

  # A url may be a comma-separated list of parts. Assembling them here is what
  # lets an artifact that only exists split on the release (a 7 GB Windows image
  # under GitHub's 2 GiB asset cap) be exported like any other build.
  if [ "${url#*,}" != "$url" ]; then
    echo "[parts] $name arrives as multiple pieces"
    : > "$dest"
    pmiss=0
    for piece in $(printf '%s' "$url" | tr ',' ' '); do
      if ! curl -fSL --retry 3 --retry-delay 5 --http1.1 -o "$dest.one" "$piece"; then
        echo "[warn] $name: piece failed $piece"; pmiss=1; break
      fi
      cat "$dest.one" >> "$dest"
      rm -f "$dest.one"
    done
    [ "$pmiss" -eq 0 ] || { fail=$((fail+1)); rm -f "$dest"; continue; }
    size=$(stat -c%s "$dest")
    actual=$(sha256sum "$dest" | cut -d' ' -f1)
    if [ -n "${want:-}" ] && [ "$want" != "-" ] && [ "$actual" != "$want" ]; then
      echo "[warn] $name: assembled checksum mismatch"
      echo "       expected $want"; echo "       actual   $actual"
      fail=$((fail+1)); rm -f "$dest"; continue
    fi
    case "$name" in
      *.iso) head -c 40000 "$dest" | grep -qa "CD001" || { echo "[warn] $name has no ISO9660 magic"; fail=$((fail+1)); rm -f "$dest"; continue; } ;;
    esac
    echo "[ok]   $name assembled from parts, $size bytes"
    printf '%s  %s\n' "$actual" "$name" > "$dest.sha256"

    # An assembled file is still subject to GitHub's per-asset cap. Win11 arrives
    # as 4 parts, joins to 6.8 GB, and then has to be split again to upload: the
    # cap applies to what we publish, not to how it arrived.
    if [ "$size" -gt "$MAX_BYTES" ]; then
      split -b "$MAX_BYTES" -d -a 2 "$dest" "$STAGE/${name}.part"
      mparts=$(ls "$STAGE/${name}".part* 2>/dev/null | wc -l || true)
      cat > "$STAGE/join-${name}.sh" <<JOIN
#!/usr/bin/env bash
# Rejoins ${name} from its parts, then verifies it.
# Parts exist because GitHub caps a single release asset at 2 GiB.
set -euo pipefail
cd "\$(dirname "\$0")"
for i in \$(seq -f "%02g" 0 \$(( ${mparts} - 1 ))); do
  [ -f "${name}.part\$i" ] || { echo "missing ${name}.part\$i" >&2; exit 1; }
done
cat ${name}.part* > ${name}
sha256sum -c ${name}.sha256
echo "Done. ${name} is ready."
JOIN
      chmod +x "$STAGE/join-${name}.sh"
      echo "[split] $name republished as ${mparts} parts"
      echo "$name | $size | $actual | release parts | ${mparts} parts" >> "$MANIFEST_OUT"
      rm -f "$dest"
    else
      echo "$name | $size | $actual | $(printf '%s' "$url" | cut -d, -f1) (parts) | $(printf '%s' "$url" | tr ',' '\n' | wc -l) parts" >> "$MANIFEST_OUT"
    fi
    count=$((count+1))
    continue
  fi

  # Probe first. A 200 with an error page body is indistinguishable from a build
  # once it is on disk and hashed, so check the response is a real file: it must
  # declare a length, and anything large must support byte ranges (a host that
  # cannot resume cannot serve a 7 GB image reliably either).
  probe=$(curl -sIL --max-time 30 "$url" | tr -d '\r' || true)
  # Status first. A 410 Gone can carry a 200-shaped body, and curl -f only
  # catches it if the status survives redirects; assert it here explicitly so
  # the rule is auditable instead of implied by a flag.
  status=$(printf '%s' "$probe" | awk 'tolower($0) ~ /^http/ {code=$2} END {print code}' | tr -d '\r')
  case "${status:-}" in
    200|206) ;;
    *) echo "[warn] $name: source returned ${status:-no status}, not a 200/206 download"; fail=$((fail+1)); continue ;;
  esac
  declared=$(printf '%s' "$probe" | awk 'tolower($0) ~ /^content-length:/ {print $2}' | tail -n 1)
  ranges=$(printf '%s' "$probe" | grep -ic 'accept-ranges: *bytes' || true)
  if [ -z "${declared:-}" ]; then
    echo "[warn] $name: source declares no Content-Length, cannot verify it is a real file"
    fail=$((fail+1)); continue
  fi
  if [ "$declared" -gt 5242880 ] && [ "${ranges:-0}" -eq 0 ]; then
    echo "[warn] $name: $declared bytes but no byte-range support; refusing a source that cannot resume"
    fail=$((fail+1)); continue
  fi

  if [ ! -s "$dest" ]; then
    code=$(curl -fSL --retry 3 --retry-delay 5 --http1.1 -C - -o "$dest.part" \
             -w '%{http_code}' "$url" || echo "fail")
    if [ "$code" = "fail" ] || { [ "$code" != "200" ] && [ "$code" != "206" ]; }; then
      echo "[warn] $name: download status '$code', not a complete fetch"
      fail=$((fail+1)); rm -f "$dest.part"; continue
    fi
    mv "$dest.part" "$dest"
  fi

  size=$(stat -c%s "$dest")
  if [ "$size" -gt "$MAX_BYTES" ]; then
    # GitHub caps one release asset at 2 GiB, so anything larger ships as parts
    # with a join script. Splitting here means the export stays one command
    # instead of handing back a folder of files and a note.
    echo "[split] $name is $size bytes, splitting into parts under 2 GiB"
    split -b "$MAX_BYTES" -d -a 2 "$dest" "$STAGE/${name}.part"
    parts=$(ls "$STAGE/${name}".part* 2>/dev/null | wc -l || true)
    cat > "$STAGE/join-${name}.sh" <<JOIN
#!/usr/bin/env bash
# Rejoins ${name} from its parts, then verifies it.
# Parts exist only because GitHub caps a single release asset at 2 GiB.
set -euo pipefail
cd "\$(dirname "\$0")"
for i in \$(seq -f "%02g" 0 \$(( ${parts} - 1 ))); do
  [ -f "${name}.part\$i" ] || { echo "missing ${name}.part\$i" >&2; exit 1; }
done
cat ${name}.part* > ${name}
sha256sum -c ${name}.sha256
echo "Done. ${name} is ready."
JOIN
    chmod +x "$STAGE/join-${name}.sh"
    actual=$(sha256sum "$dest" | cut -d' ' -f1)
    printf '%s  %s\n' "$actual" "$name" > "$STAGE/${name}.sha256"
    echo "$name | $size | $actual | $url | ${parts} parts" >> "$MANIFEST_OUT"
    rm -f "$dest"          # keep the disk clear; the parts are the deliverable
    count=$((count+1))
    continue
  fi
  if [ "$size" -ne "$declared" ]; then
    echo "[warn] $name: got $size bytes, source declared $declared (truncated or different object)"
    fail=$((fail+1)); rm -f "$dest"; continue
  fi
  if [ "$size" -lt 1048576 ] && [ "${declared}" -gt 1048576 ]; then
    echo "[warn] $name is only $size bytes for a $declared byte artifact"
    fail=$((fail+1)); rm -f "$dest"; continue
  fi

  # An .iso that is not an ISO9660 image is a mislabel, which is how a v3.9.0
  # build ended up published under a 26.04 filename. Check the magic, not the name.
  case "$name" in
    *.iso)
      if ! head -c 40000 "$dest" | grep -qa "CD001"; then
        echo "[warn] $name does not contain ISO9660 magic; not publishing it as an ISO"
        fail=$((fail+1)); rm -f "$dest"; continue
      fi
      ;;
  esac

  actual=$(sha256sum "$dest" | cut -d' ' -f1)

  if [ -n "${want:-}" ] && [ "$want" != "-" ]; then
    if [ "$actual" != "$want" ]; then
      echo "[FAIL] $name checksum mismatch"
      echo "       expected $want"
      echo "       actual   $actual"
      echo "       Refusing to publish a file that does not match its recorded hash."
      fail=$((fail+1)); continue
    fi
    echo "[ok]   $name sha256 verified"
  else
    echo "[ok]   $name recorded $actual"
  fi

  printf '%s  %s\n' "$actual" "$name" > "$dest.sha256"
  echo "$name | $size | $actual | $url" >> "$MANIFEST_OUT"
  count=$((count+1))
done < "$MANIFEST"

echo
echo "staged $count artifact(s), $fail problem(s) in $STAGE"
ls -lh "$STAGE" | tail -n +2

if [ "$DRY_RUN" -eq 1 ]; then
  echo "[dry-run] not publishing"
  exit 0
fi
[ "$count" -gt 0 ] || die "nothing staged"
if [ "$fail" -gt 0 ]; then
  die "$fail artifact(s) failed validation. Publishing a subset would make a known-bad artifact look verified, so nothing was published. Fix the source or remove the entry, then re-run."
fi

if ! command -v gh >/dev/null 2>&1; then
  die "gh CLI not found; staged files are in $STAGE, publish them yourself"
fi

echo
echo "[publish] -> $REPO tag $TAG (draft first: immutable releases reject asset uploads with HTTP 422)"
# Immutable releases lock their asset list at publish time. Creating the
# release live and uploading afterwards therefore fails (Export #12,
# 2026-12-22: HTTP 422 on the ISO). The only safe order is draft ->
# upload every asset -> verify -> publish.
existing="$(gh api "repos/$REPO/releases?per_page=100" \
  --jq "[.[] | select(.tag_name == \"$TAG\")][0] // empty" 2>/dev/null || true)"
if [ -n "$existing" ]; then
  is_draft="$(printf '%s' "$existing" | jq -r '.draft')"
  if [ "$is_draft" != "true" ]; then
    die "release $TAG already exists and is published (immutable); its assets cannot be changed. Re-run with a fresh tag (e.g. ${TAG}-r2). Nothing was uploaded."
  fi
  echo "  draft release exists, deleting its assets so the tag mirrors this export"
  for a in $(gh release view "$TAG" --repo "$REPO" --json assets --jq '.assets[].name'); do
    gh release delete-asset "$TAG" "$a" --repo "$REPO" --yes >/dev/null 2>&1 || true
  done
else
  gh release create "$TAG" --repo "$REPO" \
    --title "StormRaven OS builds $TAG" \
    --notes "Every build exported from every agent, with sidecars and a manifest. Each file was downloaded and hashed during the export." \
    --draft --latest=false
fi

gh release upload "$TAG" "$STAGE"/* --repo "$REPO" --clobber

echo "[verify] checking draft assets by digest before publishing"
release_id="$(gh api "repos/$REPO/releases?per_page=100" \
  --jq "[.[] | select(.tag_name == \"$TAG\")][0].id // empty")"
[ -n "$release_id" ] || die "draft release $TAG not found after upload; not publishing"
assets_json="$(gh api "repos/$REPO/releases/$release_id/assets?per_page=100")"
rc=0
for f in "$STAGE"/*; do
  n="$(basename "$f")"
  want_size="$(stat -c%s "$f")"
  want_sha="$(sha256sum "$f" | cut -d' ' -f1)"
  got="$(printf '%s' "$assets_json" | jq -r --arg n "$n" \
    '[.[] | select(.name == $n)][0] | if . == null then "missing" else "\(.size) \(.digest // "nodigest")" end')"
  case "$got" in
    "$want_size sha256:$want_sha") echo "[ok]   $n (draft digest)" ;;
    "$want_size nodigest") echo "[ok]   $n (draft size; no digest reported)" ;;
    *) echo "[FAIL] $n draft asset mismatch: want '$want_size sha256:$want_sha', got '$got'"; rc=1 ;;
  esac
done
[ "$rc" -eq 0 ] || die "draft verification failed; release $TAG left as draft, nothing published"

echo "[publish] draft verified, publishing $TAG"
gh release edit "$TAG" --repo "$REPO" --draft=false --latest=false

echo "[verify] reading every asset back from the published URL"
base="https://github.com/$REPO/releases/download/$TAG"
rc=0
for sc in "$STAGE"/*.sha256; do
  n=$(basename "$sc" .sha256)
  expected=$(cut -d' ' -f1 "$sc")

  # A split artifact has no single asset; it has .part00, .part01, ... and the
  # sidecar describes the joined file. Hash the joined bytes, not the parts, or
  # verification fails on a perfectly good export.
  parts=$(ls "$STAGE/${n}".part* 2>/dev/null | wc -l || true)
  if [ "$parts" -gt 0 ]; then
    echo "[get]  $n ($parts parts)"
    : > "/tmp/verify-$n"
    miss=0
    for p in $(seq -f "%02g" 0 $((parts - 1))); do
      curl -fSL --retry 3 -o "/tmp/verify-$n.p$p" "$base/${n}.part$p" || { echo "[FAIL] ${n}.part$p missing"; miss=1; break; }
      cat "/tmp/verify-$n.p$p" >> "/tmp/verify-$n"
      rm -f "/tmp/verify-$n.p$p"
    done
    [ "$miss" -eq 0 ] || { rc=1; rm -f "/tmp/verify-$n"; continue; }
  else
    curl -fSL --retry 3 -o "/tmp/verify-$n" "$base/$n" || { echo "[FAIL] $n missing"; rc=1; continue; }
  fi

  actual=$(sha256sum "/tmp/verify-$n" | cut -d' ' -f1)
  if [ "$actual" = "$expected" ]; then
    echo "[ok]   $n"
  else
    echo "[FAIL] $n read-back mismatch"
    rc=1
  fi
  rm -f "/tmp/verify-$n"
done

echo
echo "download page: https://github.com/$REPO/releases/tag/$TAG"
[ "$rc" -eq 0 ] || die "read-back verification failed; do not announce this release"
echo "all assets verified from the published URLs"
