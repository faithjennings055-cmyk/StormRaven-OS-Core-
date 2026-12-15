import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "StormRaven.Python"))
from tech_support import load_registry, route  # noqa: E402


def test_registry_has_nine_realms():
    reg = load_registry()
    assert len(reg["agents"]) == 9
    assert reg["orchestrator"] == "zulu"


def test_routes():
    assert route("live usb overlay full, wifi down")["id"] == "midgard"
    assert route("backup restore soul-bind vault")["id"] == "niflheim"
    assert route("suspicious process, quarantine it")["id"] == "helheim"
    assert route("hello there")["id"] == "zulu"
