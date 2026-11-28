#!/usr/bin/env python3
"""
Stage, verify, and publish the install scripts to a rolling GitHub release.

Why this exists: installers are fetched with curl and checked against a .sha256
sidecar. Two things break that if they are served from raw.githubusercontent:

  1. CDN lag. The script updates immediately, the sidecar can stay cached for
     max-age=300, so a correct file fails its checksum and the install dies.
  2. Silent drift. Release assets and the repo go out of step unless something
     pushes them on every change.

Release assets are not subject to that cache, and the URL is stable, so they are
the right home. This keeps them in step with the repo.

Usage:
  sync-install-scripts.py --stage DIR          # build DIR with scripts + sidecars
  sync-install-scripts.py --check              # manifest only, no writing
Exit codes: 0 ok, 1 manifest problem, 2 missing script, 3 verification failed
"""
import argparse
import hashlib
import os
import shutil
import sys


def load_manifest(path):
    entries, errors = [], []
    seen = {}
    with open(path, "r", encoding="utf-8") as fh:
        for lineno, raw in enumerate(fh, 1):
            line = raw.split("#", 1)[0].strip()
            if not line:
                continue
            parts = line.split()
            if len(parts) != 2:
                errors.append(f"{path}:{lineno}: expected '<name> <path>', got {line!r}")
                continue
            name, src = parts
            if name in seen:
                errors.append(
                    f"{path}:{lineno}: {name!r} already published from {seen[name]!r}; "
                    "one name can only map to one script"
                )
                continue
            seen[name] = src
            entries.append((name, src))
    return entries, errors


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--manifest", default="distro/ci/install-scripts.manifest")
    ap.add_argument("--stage", help="directory to build with scripts and sidecars")
    ap.add_argument("--check", action="store_true", help="validate manifest only")
    args = ap.parse_args()

    if not os.path.isfile(args.manifest):
        print(f"[FAIL] manifest not found: {args.manifest}", file=sys.stderr)
        return 1

    entries, errors = load_manifest(args.manifest)
    if errors:
        for e in errors:
            print(f"[FAIL] {e}", file=sys.stderr)
        return 1
    if not entries:
        print("[FAIL] manifest lists nothing", file=sys.stderr)
        return 1

    missing = [(n, p) for n, p in entries if not os.path.isfile(p)]
    if missing:
        for n, p in missing:
            print(f"[FAIL] {n} -> {p} does not exist", file=sys.stderr)
        return 2

    print(f"[*] {len(entries)} scripts in the manifest")
    digests = {}
    for name, src in entries:
        digest = sha256(src)
        digests[name] = digest
        marker = "" if os.path.basename(src) == name else f"  (from {src})"
        print(f"    {name:26} {digest[:16]}…{marker}")

    if args.check:
        print("[PASS] manifest is consistent")
        return 0

    if not args.stage:
        print("[FAIL] nothing to do: pass --stage DIR or --check", file=sys.stderr)
        return 1

    stage = args.stage
    shutil.rmtree(stage, ignore_errors=True)
    os.makedirs(stage, exist_ok=True)

    failures = 0
    for name, src in entries:
        dest = os.path.join(stage, name)
        shutil.copyfile(src, dest)
        os.chmod(dest, 0o755)
        # Sidecar must name the published filename, not the repo path, or
        # sha256sum -c fails even when the bytes are right.
        sidecar = os.path.join(stage, name + ".sha256")
        with open(sidecar, "w", encoding="utf-8") as fh:
            fh.write(f"{digests[name]}  {name}\n")
        if sha256(dest) != digests[name]:
            print(f"[FAIL] {name} changed between hash and copy", file=sys.stderr)
            failures += 1

    if failures:
        return 3

    print(f"[PASS] staged {len(entries)} scripts and {len(entries)} sidecars in {stage}")
    with open(os.path.join(stage, "MANIFEST.txt"), "w", encoding="utf-8") as fh:
        fh.write("published-name  sha256  source\n")
        for name, src in entries:
            fh.write(f"{name}  {digests[name]}  {src}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
