#!/usr/bin/env python3
"""
export-builds.py - collect every StormRaven agent's build output in one pass.

Each agent hosts a machine-readable inventory at /inventory.json (this repo's
webserver serves one; the route lists every artifact with size and sha256, taken
from the published .sha256 sidecar where present). This tool walks the agent
registry, pulls those inventories, downloads each artifact, verifies the hash it
was told to expect, and writes one report plus an optional bundle.

Design notes worth knowing:
  * Verification is the point. A download that is not hashed is not exported -
    a bundle of unverified binaries is worse than no bundle, because it looks
    authoritative.
  * Inventories are advisory, not trusted. Nothing is written into the output
    under a name an agent chose without the hash matching what that agent
    published.
  * Missing /inventory.json falls back to probing a canonical filename list, so
    an agent that has not added the route still exports.
  * --dry-run touches nothing and prints exactly what would be fetched.

Usage:
  ./export-builds.py --dry-run
  ./export-builds.py --out ./exports
  ./export-builds.py --out ./exports --bundle stormraven-fleet.tar.gz
  ./export-builds.py --agent sugarplum        # just one
  ./export-builds.py --include-large          # ISOs over 100 MiB too

Exit codes:
  0  every fetched artifact verified
  1  at least one artifact failed verification or download
  2  bad arguments, or no agent produced an inventory
"""

import argparse
import concurrent.futures
import hashlib
import json
import os
import re
import shutil
import sys
import tarfile
import time
import urllib.error
import urllib.parse
import urllib.request

DEFAULT_AGENTS = {
    "sugarplum": "https://sugarplum-at-faith-s-workspace.skydive.app",
    "echo": "https://echo-at-faith-s-workspace-2.skydive.app",
    "echo-legacy": "https://echo-at-faith-s-workspace.skydive.app",
    "tucker": "https://01a11428-2aab-7e12-9d89-3543f658a191.skydive.app",
    "sunray": "https://sunray-at-faith-s-workspace.skydive.app",
}

# Probing these when an agent has no /inventory.json keeps it working today.
CANONICAL_FILES = [
    "StormRavenOS.apk",
    "StormRavenOS.ipa",
    "StormRavenOS-Tiny-32bit-UEFI.iso",
    "StormRavenOS-v3.9.0-i386.iso",
    "StormRavenOS-Ubuntu-26.04-amd64.iso",
    "StormRavenOS-Win10-Infinity-v3.9.0-x64.zip",
    "StormRavenOS-Win11-Full-v3.9.0-x64.zip",
    "Surface3-EFI-Boot-Kit.zip",
    "StormRavenOS.mobileconfig",
    "all.mobileconfig",
    "manifest.plist",
]

# Stable /file/<alias> routes the crew standardised on. Each agent names its
# artifact differently, so the real filename is read from Content-Disposition
# rather than guessed. This is what lets one tool cover the whole fleet without
# every agent having to publish an inventory first.
ALIASES = [
    "android", "apk", "ios", "ipa", "tiny", "ubuntu", "win11",
    "win10-surface", "surface-efi", "asc-check", "asc-sign-ship",
    "gnome", "github-release",
]

CHUNK = 1 << 20
TIMEOUT = 60          # artifact downloads
PROBE_TIMEOUT = 6     # discovery: a dead alias must not stall the run


def log(msg, file=None):
    print(msg, file=file or sys.stdout, flush=True)


def fetch_json(url, timeout=TIMEOUT):
    req = urllib.request.Request(url, headers={"user-agent": "stormraven-exporter"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode("utf-8", "replace"))


def head(url, timeout=TIMEOUT):
    """Return (status, size) without downloading the body."""
    req = urllib.request.Request(url, method="HEAD", headers={"user-agent": "stormraven-exporter"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            length = r.headers.get("content-length")
            return r.status, int(length) if length and length.isdigit() else None
    except urllib.error.HTTPError as e:
        return e.code, None
    except Exception:
        return None, None



def head_full(url, timeout=PROBE_TIMEOUT):
    """Return (status, size, content-disposition) without downloading the body."""
    req = urllib.request.Request(url, method="HEAD", headers={"user-agent": "stormraven-exporter"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            length = r.headers.get("content-length")
            return (
                r.status,
                int(length) if length and length.isdigit() else None,
                r.headers.get("content-disposition"),
            )
    except urllib.error.HTTPError as e:
        return e.code, None, None
    except Exception:
        return None, None, None


def sidecar_hash(base, name, extra=None, timeout=PROBE_TIMEOUT):
    """Read the published .sha256 for an artifact, if the agent ships one.

    Agents naming an artifact differently from its /file/<alias> route publish
    the sidecar beside the alias, not beside the real filename, so both are
    tried before giving up.
    """
    candidates = [f"{base.rstrip('/')}/{urllib.parse.quote(name)}.sha256",
                  f"{base.rstrip('/')}/file/{urllib.parse.quote(name)}.sha256"]
    if extra:
        candidates.insert(0, extra)
    for candidate in candidates:
        try:
            with urllib.request.urlopen(
                urllib.request.Request(candidate, headers={"user-agent": "stormraven-exporter"}),
                timeout=timeout,
            ) as r:
                text = r.read().decode("utf-8", "replace")
            for tok in text.split():
                if len(tok) == 64 and all(c in "0123456789abcdefABCDEF" for c in tok):
                    return tok.lower()
        except Exception:
            continue
    return None


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(CHUNK), b""):
            h.update(chunk)
    return h.hexdigest()


def download(url, dest, expect_sha=None, expect_size=None):
    """Stream to disk, hashing as we go.

    Returns (ok, actual_sha, size, error). A short read is reported as a
    truncation rather than a checksum failure: they are different problems and
    blaming the hash sends someone looking in the wrong place.
    """
    tmp = dest + ".part"
    h = hashlib.sha256()
    size = 0
    declared = expect_size
    try:
        req = urllib.request.Request(url, headers={"user-agent": "stormraven-exporter"})
        with urllib.request.urlopen(req, timeout=TIMEOUT) as r, open(tmp, "wb") as out:
            length = r.headers.get("content-length")
            if length and length.isdigit():
                declared = int(length)
            while True:
                chunk = r.read(CHUNK)
                if not chunk:
                    break
                out.write(chunk)
                h.update(chunk)
                size += len(chunk)
    except Exception as e:
        if os.path.exists(tmp):
            os.unlink(tmp)
        return False, None, size, f"{type(e).__name__}: {e}"

    if declared and size != declared:
        os.unlink(tmp)
        pct = 100.0 * size / declared
        return False, None, size, (
            f"truncated: received {size:,} of {declared:,} bytes ({pct:.1f}%)"
        )

    actual = h.hexdigest()
    if expect_sha and actual != expect_sha:
        os.unlink(tmp)
        return False, actual, size, f"sha256 mismatch (expected {expect_sha[:16]}…, got {actual[:16]}…)"
    os.replace(tmp, dest)
    return True, actual, size, None


def inventory_for(agent, base):
    """Return (files, source) where files is [{name,url,size,sha256}]."""
    try:
        data = fetch_json(base.rstrip("/") + "/inventory.json")
        files = []
        for f in data.get("files", []):
            name = f.get("name")
            if not name:
                continue
            url = f.get("url") or f"{base.rstrip('/')}/{urllib.parse.quote(name)}"
            files.append({
                "name": name,
                "url": url,
                "size": f.get("size"),
                "sha256": (f.get("sha256") or "").lower() or None,
            })
        if files:
            return files, "inventory"
    except Exception:
        pass

    # Fallback: probe canonical names, then the /file/<alias> routes. The alias
    # route reports the real filename in Content-Disposition, so we end up with
    # the same name the agent uses rather than an invented one.
    found = []
    seen = set()

    def add(url, name_hint, alias_sidecar=None, require_disposition=False):
        status, size, disposition = head_full(url)
        if status != 200:
            return
        name = name_hint
        if disposition:
            m = re.search(r'filename="?([^";]+)"?', disposition)
            if m:
                name = m.group(1)
        elif require_disposition:
            # An alias that answers 200 but names no file is a page or a
            # redirect, not an artifact. Exporting it produces junk entries.
            return
        if name in seen:
            return
        seen.add(name)
        found.append({
            "name": name,
            "url": url,
            "size": size,
            "sha256": sidecar_hash(base, name, extra=alias_sidecar),
            "via_alias": alias_sidecar is not None,
        })

    # Aliases first, as a completed phase: a /file/<alias> route is what the
    # crew standardised on and it is Range-capable. Some agents also serve the
    # bare filename, but that path has been seen to ignore Range and return a
    # different body, so it must not win a name collision.
    #
    # Phase order matters and a single pool does not give it: map() yields in
    # completion order, so a fast bare-filename HEAD can beat a slow alias and
    # take the name. Finish the alias phase before starting the name phase.
    alias_targets = [
        (f"{base.rstrip('/')}/file/{a}", a, f"{base.rstrip('/')}/file/{a}.sha256", True)
        for a in ALIASES
    ]
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        list(pool.map(lambda t: add(*t), alias_targets))

    name_targets = [
        (f"{base.rstrip('/')}/{urllib.parse.quote(n)}", n, None, False)
        for n in CANONICAL_FILES
    ]
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        list(pool.map(lambda t: add(*t), name_targets))

    return found, "probe" if found else "none"


def main():
    ap = argparse.ArgumentParser(description="Export every agent's build artifacts.")
    ap.add_argument("--out", default="exports")
    ap.add_argument("--agent", action="append", help="limit to these agent names")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--bundle", help="also write a tar.gz of everything verified")
    ap.add_argument("--include-large", action="store_true",
                    help="include artifacts over 100 MiB (ISOs)")
    ap.add_argument("--large-threshold-mb", type=int, default=100)
    ap.add_argument("--jobs", type=int, default=3,
                    help="parallel downloads; higher risks the host truncating")
    args = ap.parse_args()

    agents = dict(DEFAULT_AGENTS)
    if args.agent:
        unknown = [a for a in args.agent if a not in agents]
        if unknown:
            print(f"[FAIL] unknown agent(s): {', '.join(unknown)}", file=sys.stderr)
            print(f"       known: {', '.join(agents)}", file=sys.stderr)
            return 2
        agents = {a: agents[a] for a in args.agent}

    threshold = args.large_threshold_mb * 1024 * 1024

    log("=== StormRaven fleet export ===")
    log(f"agents: {', '.join(agents)}")
    if not args.include_large:
        log(f"skipping artifacts over {args.large_threshold_mb} MiB (use --include-large)")

    inventory = {}

    def discover(item):
        agent, base = item
        files, source = inventory_for(agent, base)
        return agent, files, source

    with concurrent.futures.ThreadPoolExecutor(max_workers=len(agents)) as pool:
        for agent, files, source in pool.map(discover, agents.items()):
            log(f"  {agent:12} {len(files):3d} artifacts  ({source})")
            inventory[agent] = files

    any_inventory = any(inventory.values())

    if not any_inventory:
        print("[FAIL] no agent returned an inventory or a probeable artifact", file=sys.stderr)
        return 2

    # Build the work list.
    work = []
    skipped = []
    for agent, files in inventory.items():
        for f in files:
            if f["size"] and f["size"] > threshold and not args.include_large:
                skipped.append((agent, f["name"], f["size"]))
                continue
            if not f["sha256"]:
                skipped.append((agent, f["name"], f["size"]))
                continue
            work.append((agent, f))

    if skipped:
        log("")
        log(f"  skipping {len(skipped)} artifact(s): no published hash, or over the size limit")
        for agent, name, size in skipped[:10]:
            why = "no hash"
            if size and size > threshold:
                why = f"{size/1024**2:.0f} MiB"
            log(f"    {agent:12} {name}  ({why})")
        if len(skipped) > 10:
            log(f"    … and {len(skipped) - 10} more")

    total = sum(f["size"] or 0 for _, f in work)
    log("")
    log(f"  {len(work)} artifacts to fetch, {total/1024**3:.2f} GiB")

    if args.dry_run:
        log("")
        for agent, f in work[:40]:
            log(f"    {agent:12} {f['name']:48} {(f['size'] or 0)/1024**2:8.1f} MiB  {f['sha256'][:12]}…")
        if len(work) > 40:
            log(f"    … and {len(work) - 40} more")
        log("")
        log("=== dry run, nothing written ===")
        return 0

    os.makedirs(args.out, exist_ok=True)
    results = []

    def do(item):
        agent, f = item
        dest_dir = os.path.join(args.out, agent)
        os.makedirs(dest_dir, exist_ok=True)
        dest = os.path.join(dest_dir, f["name"])

        # A server closing early under load is transient, so retry it. A
        # genuine hash mismatch is not retried: those bytes are wrong, and
        # hammering the host will not change that.
        ok = False
        actual = size = None
        err = None
        for attempt in range(1, 4):
            ok, actual, size, err = download(f["url"], dest, f["sha256"], f.get("size"))
            if ok or (err and err.startswith("sha256 mismatch")):
                break
            if attempt < 3:
                time.sleep(2 * attempt)
        return {
            "agent": agent,
            "name": f["name"],
            "url": f["url"],
            "expected": f["sha256"],
            "actual": actual,
            "size": size,
            "ok": ok,
            "error": err,
            "attempts": attempt,
            "path": dest if ok else None,
        }

    started = time.time()
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.jobs) as pool:
        for r in pool.map(do, work):
            results.append(r)
            mark = "ok  " if r["ok"] else "FAIL"
            extra = "" if r["ok"] else f"  {r['error']}"
            log(f"  {mark} {r['agent']:12} {r['name']}{extra}")

    # A file that matches its own sidecar can still be the wrong file under the
    # wrong name: on 2026-11-28 a43... appeared as both "Ubuntu-26.04" and
    # "Infinity-Protocol-v3.9.0", each with a matching sidecar. Integrity
    # verification cannot see that. Identity can, by noticing one hash wearing
    # two names.
    by_hash = {}
    for r in results:
        if not r["ok"] or not r["actual"]:
            continue
        by_hash.setdefault(r["actual"], []).append(f"{r['agent']}/{r['name']}")
    aliases = {h: names for h, names in by_hash.items() if len({n.split("/",1)[1] for n in names}) > 1}

    good = [r for r in results if r["ok"]]
    bad = [r for r in results if not r["ok"]]
    elapsed = time.time() - started
    goodbytes = sum(r["size"] for r in good)

    report = {
        "generatedAt": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "agents": list(agents),
        "verified": len(good),
        "failed": len(bad),
        "bytes": goodbytes,
        "seconds": round(elapsed, 1),
        "skipped": [{"agent": a, "name": n, "size": s} for a, n, s in skipped],
        "same_bytes_different_names": {h: names for h, names in aliases.items()},
        "files": results,
    }
    report_path = os.path.join(args.out, "export-report.json")
    with open(report_path, "w", encoding="utf-8") as fh:
        json.dump(report, fh, indent=2)

    log("")
    log(f"  verified {len(good)} of {len(results)} artifacts, {goodbytes/1024**3:.2f} GiB in {elapsed:.1f}s")

    if aliases:
        log("")
        log(f"  WARNING: {len(aliases)} file(s) are published under more than one name.")
        log("           Every hash matches its sidecar, so integrity checks pass.")
        log("           This is how a build ends up mislabelled:")
        for h, names in aliases.items():
            log(f"             {h[:16]}…  <- {', '.join(names)}")
    log(f"  report: {report_path}")

    if args.bundle and good:
        bundle_path = args.bundle if os.path.isabs(args.bundle) else os.path.join(args.out, args.bundle)
        with tarfile.open(bundle_path, "w:gz") as tar:
            tar.add(report_path, arcname="export-report.json")
            for r in good:
                tar.add(r["path"], arcname=f"{r['agent']}/{r['name']}")
        digest = sha256_file(bundle_path)
        with open(bundle_path + ".sha256", "w", encoding="utf-8") as fh:
            fh.write(f"{digest}  {os.path.basename(bundle_path)}\n")
        log(f"  bundle: {bundle_path} ({os.path.getsize(bundle_path)/1024**2:.1f} MiB)")
        log(f"  sha256: {digest}")

    if bad:
        log("")
        log(f"  {len(bad)} artifact(s) did not verify:", file=sys.stderr)
        for r in bad:
            print(f"    {r['agent']}/{r['name']}: {r['error']}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
