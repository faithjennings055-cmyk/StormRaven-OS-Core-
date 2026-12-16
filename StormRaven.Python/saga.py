"""Saga voice/TTS — NOT_IMPLEMENTED (no speech backend wired up)."""

STATUS = "NOT_IMPLEMENTED"


class Saga:
    status = STATUS

    def speak(self, text):
        return {"ok": False, "status": STATUS, "spoken": False}
