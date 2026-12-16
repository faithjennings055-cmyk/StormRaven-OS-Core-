"""Luci key presence check.

verify_key() only reports whether the key FILE exists. That is not
authentication and must never be reported as AUTHORIZED.
"""
import os

from constants import KEY_PATH


def verify_key():
    return os.path.exists(KEY_PATH)


def key_status():
    return "KEY_FILE_PRESENT" if verify_key() else "KEY_FILE_ABSENT"
