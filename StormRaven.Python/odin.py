import sys, os, time, json
try:
    from rich.console import Console
except ImportError:
    class Console:
        def print(self, *args, **kwargs):
            print(*args)
from bifrost import Bifrost
from heimdall import Heimdall
from thor import Thor
from freya import Freya
from saga import Saga
import luci, solomon, heketa, lynn
from constants import ensure_dirs

# Colors
CYAN = "\033[96m"
YELLOW = "\033[93m"
GREEN = "\033[92m"
RED = "\033[91m"
RESET = "\033[0m"
AMETHYST = "#9D50BB"

console = Console()

class Odin:
    def __init__(self, quiet=False):
        ensure_dirs()
        self.voice = Saga()
        self.mind = Freya()
        self.guard = Heimdall()
        self.bridge = Bifrost()
        self.hammer = Thor()
        self.autonomous_active = False

        if not quiet:
            if sys.stdout.isatty():
                os.system('cls' if os.name == 'nt' else 'clear')

            # Manifest Pentagram
            pentagram = f"[bold {AMETHYST}]" + """
            .           
           / \\          
      .----/---\\----.   
       \\  /   \\  /    
        \\/     \\/     
        /\\     /\\     
       /  \\   /  \\    
      '----'---'----'[/]"""
            console.print(pentagram, justify="center")
            console.print(f"[{AMETHYST}]--- STORMR_OS: LEVIATHAN CORE v5.0 ---[/{AMETHYST}]", justify="center")

            # Run Infrastructure Checks
            console.print(f"[*] LUCI: [bold yellow]{luci.key_status()}[/] (presence only, not authentication)")
            solomon.apply_seal()
            heketa.run_audit()
            lynn.status()

    def execute_command(self, raw_cmd):
        cmd_str = (raw_cmd or "telemetry").strip()
        lower = cmd_str.lower()

        if lower in ("telemetry", "status", "odin", "pantheon"):
            tel = self.hammer.get_telemetry()
            autonomous = self.mind.think_autonomously(tel)
            return {
                "ok": True,
                "pantheon": "STORMR_OS: LEVIATHAN CORE v5.0",
                "distro": "Ubuntu 24.04 LTS (Noble Numbat)",
                "modules": {
                    "luci": luci.key_status(),
                    "solomon": solomon.STATUS,
                    "heketa": heketa.STATUS,
                    "saga": Saga.status,
                    "lynn": "HONEYCOMB_ONLINE_616_CELLS"
                },
                "telemetry": tel,
                "freya": autonomous or {"type": "nominal", "intent": "hold_focus", "summary": f"Telemetry nominal (CPU {tel['cpu']}%, RAM {tel['ram']}%)"}
            }

        if lower in ("check_ip", "ip"):
            tel = self.hammer.get_telemetry()
            from command_allowlist import classify
            verdict = classify("check_ip")
            allowed = bool(verdict["allowed"] and verdict["cmd"])
            plan = {"cmd": verdict["cmd"] or ""}
            proc = os.popen(verdict["cmd"]).read().strip() if allowed else "BLOCKED"
            return {
                "ok": allowed,
                "module": "Bifrost -> Thor",
                "intent": "check_ip",
                "translatedCmd": plan["cmd"],
                "allowlist": "PASS" if allowed else "BLOCKED",
                "output": proc,
                "telemetry": tel
            }

        if lower in ("heimdall", "heimdall_scan", "audit"):
            tel = self.hammer.get_telemetry()
            probes = [
                {"cmd": "ip a", "safe": self.guard.audit("ip a")},
                {"cmd": "uname -srm", "safe": self.guard.audit("uname -srm")},
                {"cmd": "rm -rf /", "safe": self.guard.audit("rm -rf /")},
                {"cmd": ":(){ :|:& };:", "safe": self.guard.audit(":(){ :|:& };:")}
            ]
            return {
                "ok": True,
                "module": "Heimdall Security Guard",
                "status": "SHIELD_ACTIVE",
                "blacklistRules": len(self.guard.blacklist),
                "probes": probes,
                "telemetry": tel
            }

        if lower in ("demogorgon", "demogorgon_status", "lynn", "lynn_status"):
            tel = self.hammer.get_telemetry()
            from demogorgon import get_demogorgon
            return {
                "ok": True,
                "module": "Demogorgon Endlessh Tarpit & Lynn Honeycomb Defense",
                "demogorgon": get_demogorgon().status_report(limit=15),
                "telemetry": tel,
            }

        if lower in ("freya", "freya_think", "think"):
            tel = self.hammer.get_telemetry()
            autonomous = self.mind.think_autonomously(tel)
            chat_reply = self.mind.listen(cmd_str)
            return {
                "ok": True,
                "module": "Freya Autonomous Mind",
                "voice": chat_reply.get("content", "I am listening, Doctor."),
                "autonomousDecision": autonomous or {"type": "nominal", "intent": "focus_sustained", "summary": f"CPU {tel['cpu']}% / RAM {tel['ram']}% within normal operating envelope."},
                "telemetry": tel
            }

        # 1% Margin: strict allow-list (issue #35). Blacklist heuristics are
        # never the gate — only explicitly allow-listed commands execute.
        # Reject unknown intents BEFORE Heimdall/Thor (issue #35)
        plan = self.bridge.translate_command(cmd_str)
        if not plan.get("valid"):
            return {
                "ok": False,
                "module": "Bifrost",
                "intent": cmd_str,
                "allowlist": "NOT_REACHED",
                "error": plan.get("error") or plan.get("reason") or "Unknown intent rejected."
            }
        from command_allowlist import classify
        verdict = classify(cmd_str)
        # Fail closed: the allow-list is the ONLY gate. The Heimdall
        # blacklist is a secondary signal, never an execution permit,
        # and a translated-but-unlisted command must not execute.
        if not (verdict["allowed"] and verdict["cmd"]):
            return {
                "ok": False,
                "module": "Command Allowlist",
                "intent": cmd_str,
                "allowlist": "BLOCKED",
                "error": verdict.get("reason") or "Command not on the execution allow-list."
            }
        tel = self.hammer.get_telemetry()
        exec_cmd = verdict["cmd"]
        proc_out = self.hammer.strike_system(exec_cmd).get("output", "")
        return {
            "ok": True,
            "module": "Bifrost -> Heimdall -> Thor",
            "intent": cmd_str,
            "translatedCmd": plan["cmd"],
            "allowlist": "PASS",
            "output": proc_out or "Command executed.",
            "telemetry": tel
        }

    def sentinel_loop(self):
        """Autonomous Sentinel Mode"""
        print(f"{RED}[!] SENTINEL MODE ACTIVE. Monitoring system...{RESET}")
        while self.autonomous_active:
            try:
                data = self.hammer.get_telemetry()
                sys.stdout.write(f"\r{YELLOW}[AUTO] CPU: {data['cpu']}% | RAM: {data['ram']}% {RESET}")
                sys.stdout.flush()
                decision = self.mind.think_autonomously(data)
                if decision and decision.get('type') == 'command':
                    print(f"\n{RED}[!] THREAT DETECTED.{RESET}")
                time.sleep(5)
            except Exception:
                break
        print(f"\n{GREEN}[*] Sentinel Mode Disengaged.{RESET}")

    def run(self):
        while True:
            try:
                user = input(f"\n{CYAN}StormRaven{RESET} {YELLOW}❯{RESET} ").strip()
                if not user:
                    continue
                if user.lower() == "exit":
                    break

                if user.lower() == "auto":
                    self.autonomous_active = True
                    try:
                        self.sentinel_loop()
                    except KeyboardInterrupt:
                        self.autonomous_active = False
                        print("\nStopped.")
                    continue

                if user.lower() == "viz":
                    viz_path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "void_viz.py")
                    os.system(f'"{sys.executable}" "{viz_path}"')
                    continue

                # Standard Translation
                from command_allowlist import classify
                verdict = classify(user)
                if verdict["allowed"] and verdict["cmd"]:
                    self.hammer.strike_system(verdict["cmd"])
                else:
                    console.print(f"[bold red]BLOCKED:[/] {verdict.get('reason')}")

            except (KeyboardInterrupt, EOFError):
                break

if __name__ == "__main__":
    if len(sys.argv) > 1:
        arg_str = " ".join(sys.argv[1:]).strip()
        if arg_str.startswith("--json"):
            sub = arg_str.replace("--json", "", 1).strip() or "telemetry"
            print(json.dumps(Odin(quiet=True).execute_command(sub)))
        else:
            print(json.dumps(Odin(quiet=True).execute_command(arg_str), indent=2))
    else:
        Odin().run()
