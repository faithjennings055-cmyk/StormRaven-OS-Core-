"""Heketa forensic integrity auditor — NOT_IMPLEMENTED.

Previously printed a fake "audit passing" without auditing anything.
Status must never claim PASS for a no-op.
"""

STATUS = "NOT_IMPLEMENTED"


def run_audit():
    print("[*] HEKETA: NOT_IMPLEMENTED — no forensic integrity audit performed.")
    return {"ok": False, "status": STATUS}
