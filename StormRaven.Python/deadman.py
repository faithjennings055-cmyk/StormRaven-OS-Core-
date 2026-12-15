"""Deadman switch — standby by default (enabled=False).

Monitors the dev drive; on unmount it invokes ragnarok.py, which itself
refuses to act unless armed with a confirmation token (see ragnarok.py).
This module also refuses to monitor at all unless
STORMRAVEN_RAGNAROK_ARMED=1, so an accidental launch is a no-op.
"""
import os
import subprocess
import sys
import time
from datetime import datetime, timezone

from constants import DEV_DRIVE, IS_WINDOWS

enabled = False  # standby by default


def _log(msg):
    print(f"[deadman {datetime.now(timezone.utc).isoformat()}] {msg}", flush=True)


def monitor():
    if not enabled and os.environ.get("STORMRAVEN_RAGNAROK_ARMED") != "1":
        _log("REFUSED: deadman in standby (STORMRAVEN_RAGNAROK_ARMED != 1); not monitoring.")
        return False
    ragnarok = os.path.join(os.path.dirname(os.path.abspath(__file__)), "ragnarok.py")
    _log(f"Monitoring {DEV_DRIVE}; trigger target: {ragnarok}")
    time.sleep(60)
    while True:
        safe = os.path.exists(DEV_DRIVE) if IS_WINDOWS else os.path.ismount(DEV_DRIVE)
        if not safe:
            _log("Dev drive gone — invoking ragnarok (it re-verifies arming + token).")
            subprocess.run([sys.executable, ragnarok], check=False)
            return True
        time.sleep(5)


if __name__ == "__main__":
    sys.exit(0 if monitor() else 2)
