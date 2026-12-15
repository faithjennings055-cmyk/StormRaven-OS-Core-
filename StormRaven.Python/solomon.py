"""Solomon seal — check_seal() is real (drive presence); apply_seal()
is NOT_IMPLEMENTED and must not claim partition headers are shrouded."""
import os

from constants import DEV_DRIVE, IS_WINDOWS

STATUS = "NOT_IMPLEMENTED"


def check_seal():
    if IS_WINDOWS:
        return os.path.exists(DEV_DRIVE)
    return os.path.ismount(DEV_DRIVE)


def apply_seal():
    print("[†] SOLOMON: NOT_IMPLEMENTED — no seal applied, headers not shrouded.")
    return {"ok": False, "status": STATUS}
