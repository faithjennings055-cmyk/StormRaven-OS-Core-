#!/usr/bin/env python3
"""Freya CLI: talks to the StormRaven local gateway (default 127.0.0.1:8787).
Token from STORMRAVEN_GATEWAY_TOKEN. No cloud host."""
import json, os, sys, urllib.request
BASE = os.environ.get("STORMRAVEN_GATEWAY", "http://127.0.0.1:8787")
def call(path, payload=None):
    req = urllib.request.Request(BASE + path, data=json.dumps(payload).encode() if payload else None,
        headers={"Content-Type": "application/json", "X-StormRaven-Token": os.environ.get("STORMRAVEN_GATEWAY_TOKEN", "")})
    with urllib.request.urlopen(req, timeout=10) as r:
        print(r.read().decode())
if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "status"
    if cmd == "status": call("/api/status")
    elif cmd == "ask": call("/api/command", {"intent": " ".join(sys.argv[2:])})
    else: print("usage: freya-cli.py [status|ask <intent>]", file=sys.stderr); sys.exit(2)
