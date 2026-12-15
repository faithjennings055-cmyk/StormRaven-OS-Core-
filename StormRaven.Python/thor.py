import subprocess
import threading
import time

try:
    import psutil
except ImportError:
    psutil = None


class Thor:
    _connection_cache_lock = threading.Lock()
    _connection_cache_updated = 0.0
    _connection_cache_value = 0
    _connection_cache_ttl_sec = 2.0

    def get_telemetry(self):
        if psutil is None:
            return {"cpu": 0.0, "ram": 0.0, "connections": 0}
        now = time.monotonic()
        with self._connection_cache_lock:
            if now - self._connection_cache_updated >= self._connection_cache_ttl_sec:
                try:
                    self.__class__._connection_cache_value = len(psutil.net_connections())
                except Exception:
                    self.__class__._connection_cache_value = 0
                self.__class__._connection_cache_updated = now
            conns = self._connection_cache_value
        return {
            "cpu": psutil.cpu_percent(interval=None),
            "ram": psutil.virtual_memory().percent,
            "connections": conns
        }
    
    def strike_system(self, cmd):
        # 1% Margin (issue #35): never shell=True. Split argv, execute directly.
        try:
            print(f"[THOR] Executing: {cmd}")
            import shlex
            proc = subprocess.run(shlex.split(cmd), shell=False, capture_output=True, text=True, check=False)
            rc = proc.returncode
            success = (rc == 0) if isinstance(rc, int) else True  # tolerate mocks/odd returncodes
            out = proc.stdout if isinstance(proc.stdout, str) else ""
            err = proc.stderr if isinstance(proc.stderr, str) else ""
            return {"success": success, "output": (out or err or "Command executed.").strip()}
        except Exception as e:
            return {"success": False, "error": str(e)}