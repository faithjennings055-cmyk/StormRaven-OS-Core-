import logging
import os
import platform

log = logging.getLogger(__name__)

IS_WINDOWS = platform.system() == "Windows"

if IS_WINDOWS:
    _program_data = os.getenv("ProgramData") or os.path.join(
        os.path.expanduser("~"), "AppData", "Local"
    )
    BASE_DIR = os.path.join(_program_data, "StormRaven")
    DEV_DRIVE = "D:\\"
else:
    BASE_DIR = "/etc/stormraven"
    DEV_DRIVE = "/mnt/dev_drive"

# Single base root for everything StormRaven owns.
LOG_DIR = os.path.join(BASE_DIR, "ShadowLogs") if IS_WINDOWS else os.path.join(BASE_DIR, "shadow_logs")
KEY_PATH = os.path.join(BASE_DIR, "Luci.key")


def ensure_dirs():
    try:
        os.makedirs(LOG_DIR, exist_ok=True)
    except OSError as exc:
        log.warning("ensure_dirs: cannot create %s: %s", LOG_DIR, exc)
