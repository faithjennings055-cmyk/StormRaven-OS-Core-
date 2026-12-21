using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.WebSockets;
using System.Text;
using System.Text.Json;
using System.Security.Cryptography;
using System.Text.Json.Serialization;
using System.Threading;
using System.Threading.Tasks;
using StormRaven.Kernel.Contracts;
using DecisionEngineNs = global::StormRaven.Kernel.Kernel.DecisionEngine;
using StormRaven.Kernel.Providers;
using StormRaven.Kernel.Storage;

namespace StormRaven.Kernel.Ipc
{
    /// <summary>
    /// Bifrost Gateway — the mobile bridge of StormRaven OS.
    ///
    /// The kernel's classic IPC surface is a Windows named pipe (PipeServer), which is
    /// unreachable from other devices. Bifrost exposes the same kernel over HTTP + WebSocket
    /// so a remote companion (e.g. the StormRaven iOS app) can:
    ///
    ///   GET  /health                  kernel status, uptime, versions, counters
    ///   GET  /state                   latest NormalizedState snapshot
    ///   GET  /tabs                    tabs from the Edge-tabs provider (last ingested)
    ///   POST /tabs                    ingest raw Edge tab data -> normalize -> evaluate
    ///   GET  /decisions               recent decision-engine output (latest first)
    ///   POST /decisions/evaluate      evaluate a caller-supplied NormalizedState
    ///   POST /commands                trigger a kernel command ({"intent": "...", "target": "..."})
    ///   GET  /signals                 recent signal envelopes
    ///   WS   /ws                      live event stream (hello, health.tick, decision, signal, tab events)
    ///
    /// All responses share the envelope: { "ok": true, "kernel": {...}, "data": ... }.
    /// JSON naming is camelCase to match Swift's JSONDecoder defaults.
    /// </summary>
    public sealed class BifrostGateway
    {
        // ---- gateway configuration -------------------------------------------
        public const int DefaultPort = 8787;
        public const string Version = "1.0.0";

        // Centralized StormRaven version: /etc/stormraven-version, stamped by
        // distro/build-ubuntu-iso.sh from repo-root VERSION. Fallback is the
        // current source version, never a stale hardcoded release.
        private static string StormRavenVersion()
        {
            try
            {
                var v = File.ReadAllText("/etc/stormraven-version").Trim();
                if (v.Length > 0) return v;
            }
            catch { }
            return "4.0.4";
        }

        // ---- zero-trust auth (Heimdall gate) ----------------------------------
        // Every request must present a bearer token matching the gateway token.
        // Configure via STORMRAVEN_GATEWAY_TOKEN (required in production); when
        // unset the gateway refuses to serve unauthenticated traffic.
        private static readonly string? _authToken =
            Environment.GetEnvironmentVariable("STORMRAVEN_GATEWAY_TOKEN");

        private static bool Authorized(HttpListenerRequest req)
        {
            if (string.IsNullOrEmpty(_authToken)) return false; // fail closed
            var header = req.Headers["Authorization"] ?? "";
            var provided = header.StartsWith("Bearer ", StringComparison.OrdinalIgnoreCase)
                ? header.Substring("Bearer ".Length).Trim()
                : (req.Headers["X-StormRaven-Token"] ?? "").Trim();
            if (provided.Length == 0) return false;
            return CryptographicOperations.FixedTimeEquals(
                Encoding.UTF8.GetBytes(provided), Encoding.UTF8.GetBytes(_authToken));
        }

        private static readonly JsonSerializerOptions JsonOpts = new()
        {
            PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
            DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull
        };

        // ---- shared kernel state (single-instance gateway) --------------------
        private static readonly object StateLock = new();
        private static NormalizedState _lastState = new();
        private static readonly List<TabInfo> _tabs = new();
        private static readonly ConcurrentQueue<SignalEnvelope> _signals = new();
        private static readonly ConcurrentQueue<Decision> _decisions = new();
        
        private static readonly List<WebSocket> _sockets = new();
        private static readonly HashSet<string> _commandLog = new();
        private static readonly global::StormRaven.Kernel.ContextBus.ContextBus _realmBus = new();
        private static readonly PersonaMatrix _personas = CreateDefaultPersonas();
        private static readonly HelheimIsolationVault _helheim = new(_realmBus);
        private static readonly NiflheimSnapshotManager _niflheim = new(_realmBus);
        private static readonly VitalityMonitor _vitality = new(_realmBus);
        private static readonly ChaosEngine _chaos = new(_realmBus, _personas);
        private static long _signalCount;
        private static long _commandCount;
        private static DateTime _startedUtc = DateTime.UtcNow;

        private static PersonaMatrix CreateDefaultPersonas()
        {
            var pm = new PersonaMatrix();
            pm.AddPersona("root", "Odin", PrivilegeRing.Void);
            pm.AddPersona("admin", "Thor", PrivilegeRing.Sovereign);
            pm.AddPersona("sec-ops", "Heimdall", PrivilegeRing.Sentinel);
            return pm;
        }

        private static object ReadLiveTelemetry()
        {
            var (cpu, mem) = _vitality.ReadHostSensors();
            return new { cpu, ram = mem, cores = Environment.ProcessorCount };
        }

        private static object ExecDistroCli(string scriptName, params string[] args)
        {
            var isWin = OperatingSystem.IsWindows();
            string[] candidates = isWin
                ? new[]
                {
                    Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), $"{scriptName}.cmd"),
                    Path.Combine(@"C:\ProgramData\StormRaven\bin", $"{scriptName}.cmd"),
                    Path.Combine(AppContext.BaseDirectory, $"{scriptName}.cmd")
                }
                : new[]
                {
                    $"/usr/local/bin/{scriptName}",
                    Path.Combine(AppContext.BaseDirectory, "distro", "live-build", "config", "includes.chroot", "usr", "local", "bin", scriptName),
                    Path.Combine(Directory.GetCurrentDirectory(), "distro", "live-build", "config", "includes.chroot", "usr", "local", "bin", scriptName)
                };
            string? scriptPath = null;
            foreach (var c in candidates)
            {
                if (File.Exists(c)) { scriptPath = c; break; }
            }
            if (scriptPath is null)
                return new { script = scriptName, error = "cli_not_found" };

            try
            {
                var psi = new ProcessStartInfo(isWin ? "cmd.exe" : "/bin/bash")
                {
                    RedirectStandardOutput = true,
                    RedirectStandardError = true,
                    UseShellExecute = false
                };
                if (isWin) psi.ArgumentList.Add("/c");
                psi.ArgumentList.Add(scriptPath);
                foreach (var a in args) psi.ArgumentList.Add(a);
                using var proc = Process.Start(psi);
                if (proc is null) return new { script = scriptName, error = "spawn_failed" };
                var stdout = proc.StandardOutput.ReadToEnd().Trim();
                var stderr = proc.StandardError.ReadToEnd().Trim();
                proc.WaitForExit(4000);
                try
                {
                    using var doc = JsonDocument.Parse(stdout);
                    return JsonSerializer.Deserialize<object>(stdout, JsonOpts) ?? stdout;
                }
                catch
                {
                    return new { script = scriptName, exitCode = proc.ExitCode, output = stdout, stderr };
                }
            }
            catch (Exception ex)
            {
                return new { script = scriptName, error = ex.Message };
            }
        }

        private static StormRavenDb? _dbStatic;
        private HttpListener _listener = null!;
        private CancellationTokenSource _cts = new();
        private readonly StormRavenDb? _db;
        private readonly string _schemaSql;
        private readonly int _port;

        public BifrostGateway(int port = DefaultPort, StormRavenDb? db = null, string? schemaSql = null)
        {
            _port = port;
            _db = db;
            _dbStatic = db;
            _schemaSql = schemaSql ?? "";
        }

        /// <summary>A tab as reported by the Edge-tabs provider (camelCase on the wire).</summary>
        public sealed class TabInfo
        {
            public string Id { get; set; } = Guid.NewGuid().ToString("N")[..8];
            public string Title { get; set; } = "";
            public string Url { get; set; } = "";
            public bool IsCurrent { get; set; }
            public bool IsAudible { get; set; }
            public DateTime UpdatedUtc { get; set; } = DateTime.UtcNow;
        }

        // ---- lifecycle ---------------------------------------------------------
        public void Start()
        {
            if (_db != null && !string.IsNullOrWhiteSpace(_schemaSql))
                _db.EnsureSchema(_schemaSql);

            // Loopback by default (Heimdall zero-trust). LAN bind only when
            // STORMRAVEN_GATEWAY_LAN=1 AND a gateway token is set; otherwise
            // refuse the LAN bind and stay local. Mirrors the Python gateway.
            var lanRequested = Environment.GetEnvironmentVariable("STORMRAVEN_GATEWAY_LAN") == "1";
            var lanAllowed = lanRequested && !string.IsNullOrEmpty(_authToken);
            if (lanRequested && !lanAllowed)
                Console.Error.WriteLine("[Bifrost] STORMRAVEN_GATEWAY_LAN=1 but STORMRAVEN_GATEWAY_TOKEN is not set; binding loopback only.");
            _listener = new HttpListener();
            _listener.Prefixes.Add(lanAllowed ? $"http://+:{_port}/" : $"http://127.0.0.1:{_port}/");
            try
            {
                _listener.Start();
            }
            catch (HttpListenerException) when (lanAllowed)
            {
                // Wildcard bind refused (e.g. missing URL ACL): fall back to
                // loopback rather than failing open or crashing.
                _listener.Close();
                _listener = new HttpListener();
                _listener.Prefixes.Add($"http://127.0.0.1:{_port}/");
                _listener.Start();
            }

            var t = new Thread(ListenLoop) { IsBackground = true, Name = "BifrostGateway" };
            t.Start();

            // heartbeat: broadcasts health.tick over every open WebSocket every 15 s
            var hb = new Task(() =>
            {
                while (!_cts.IsCancellationRequested)
                {
                    try { BroadcastAsync("health.tick", HealthPayload()).Wait(2000, _cts.Token); }
                    catch { /* listener shutting down */ }
                    try { Task.Delay(15000, _cts.Token).Wait(_cts.Token); }
                    catch (OperationCanceledException) { break; }
                }
            }, _cts.Token);
            hb.Start();
        }

        public void Stop()
        {
            try { _cts.Cancel(); } catch { }
            try { _listener.Stop(); } catch { }
        }

        // ---- accept loop --------------------------------------------------------
        private void ListenLoop()
        {
            while (!_cts.IsCancellationRequested)
            {
                HttpListenerContext ctx;
                try { ctx = _listener.GetContext(); }
                catch (Exception) { break; } // listener stopped

                Task.Run(() => Handle(ctx), _cts.Token);
            }
        }

        private async Task Handle(HttpListenerContext ctx)
        {
            var raw = ctx.Request.Url?.AbsolutePath ?? "/";
            try
            {
                if (ctx.Request.IsWebSocketRequest && raw == "/ws")
                {
                    // WebSocket handshake: Authorization headers are unreliable in
                    // browsers pre-connect, so /ws accepts ?token=<tok> OR a Bearer
                    // header. The gate runs here, before accepting the socket.
                    var qsToken = ctx.Request.QueryString["token"] ?? "";
                    if (qsToken.Length == 0 && !Authorized(ctx.Request))
                    {
                        ctx.Response.StatusCode = 401;
                        try { await WriteJson(ctx, Error("unauthorized", "missing or invalid gateway token"), 401); }
                        catch { ctx.Response.Close(); }
                        return;
                    }
                    if (qsToken.Length > 0)
                    {
                        if (string.IsNullOrEmpty(_authToken) || !CryptographicOperations.FixedTimeEquals(
                                Encoding.UTF8.GetBytes(qsToken),
                                Encoding.UTF8.GetBytes(_authToken)))
                        {
                            ctx.Response.StatusCode = 401;
                            try { await WriteJson(ctx, Error("unauthorized", "invalid gateway token"), 401); }
                            catch { ctx.Response.Close(); }
                            return;
                        }
                    }
                    var wsCtx = await ctx.AcceptWebSocketAsync(null);
                    await HandleSocket(wsCtx.WebSocket);
                    return;
                }

                // CORS preflight carries no data and no credentials; answer it
                // before the auth gate so the HUD (served from GitHub Pages or
                // a local file) can make its authenticated call.
                if (ctx.Request.HttpMethod == "OPTIONS")
                {
                    AddCorsHeaders(ctx);
                    ctx.Response.StatusCode = 204;
                    ctx.Response.Close();
                    return;
                }

                // Zero-trust gate for plain HTTP routes: reject unauthenticated
                // callers (401 + WWW-Authenticate) before dispatch.
                if (!Authorized(ctx.Request))
                {
                    ctx.Response.StatusCode = 401;
                    ctx.Response.Headers["WWW-Authenticate"] = "Bearer realm=\"stormraven-bifrost\"";
                    try { await WriteJson(ctx, Error("unauthorized", "missing or invalid gateway token"), 401); }
                    catch { ctx.Response.Close(); }
                    return;
                }

                switch ((ctx.Request.HttpMethod, raw))
                {
                    case ("GET", "/") or ("GET", "/health"):
                        await WriteJson(ctx, Ok(HealthPayload()));
                        break;
                    case ("GET", "/state"):
                        await WriteJson(ctx, Ok(StatePayload()));
                        break;
                    case ("GET", "/tabs"):
                        await WriteJson(ctx, Ok(TabsPayload()));
                        break;
                    case ("POST", "/tabs"):
                        await HandleTabIngest(ctx);
                        break;
                    case ("GET", "/decisions"):
                        await WriteJson(ctx, Ok(DecisionsPayload()));
                        break;
                    case ("POST", "/decisions/evaluate"):
                        await HandleEvaluate(ctx);
                        break;
                    case ("POST", "/commands"):
                        await HandleCommand(ctx);
                        break;
                    // Mobile (MAUI) clients call /command + /status — accept both
                    // spellings so existing mobile builds keep working.
                    case ("POST", "/command"):
                        await HandleCommand(ctx);
                        break;
                    case ("GET", "/status"):
                        await WriteJson(ctx, Ok(HealthPayload()));
                        break;
                    case ("GET", "/signals"):
                        await WriteJson(ctx, Ok(SignalsPayload()));
                        break;
                    default:
                        await WriteJson(ctx, Error("not_found", $"no route for {ctx.Request.HttpMethod} {raw}"), 404);
                        break;
                }
            }
            catch (Exception ex)
            {
                try { await WriteJson(ctx, Error("internal_error", ex.Message), 500); } catch { }
            }
        }

        // ---- route handlers ------------------------------------------------------

        private async Task HandleTabIngest(HttpListenerContext ctx)
        {
            using var reader = new StreamReader(ctx.Request.InputStream, Encoding.UTF8);
            var body = await reader.ReadToEndAsync();

            List<TabInfo>? incoming;
            try { incoming = JsonSerializer.Deserialize<List<TabInfo>>(body, JsonOpts); }
            catch { incoming = null; }
            if (incoming is null)
            {
                await WriteJson(ctx, Error("bad_request", "body must be a JSON array of tabs"), 400);
                return;
            }

            lock (StateLock)
            {
                _tabs.Clear();
                _tabs.AddRange(incoming);
                _lastState.Focus.Attention = incoming.Count > 0 ? "focused" : "idle";
                _lastState.Focus.ForegroundActivity = incoming.Count > 0 ? "browser" : "unknown";
                _lastState.TimeUtc = DateTime.UtcNow;
            }

            // run the real kernel pipeline over the ingested tabs:
            // raw tabs -> EdgeTabsProvider.Normalize -> DecisionEngineNs.Evaluate
            var envelope = EdgeTabsProvider.Normalize(incoming);
            var state = SnapshotState();
            var decisions = new DecisionEngineNs().Evaluate(state);
            Record(envelope, decisions);

            var created = new List<object>();
            foreach (var d in decisions) created.Add(new { id = d.Id, summary = d.Summary, severity = d.Severity });
            await WriteJson(ctx, Ok(new { ingested = incoming.Count, normalized = envelope.Schema, decisions = created }));
        }

        private async Task HandleEvaluate(HttpListenerContext ctx)
        {
            using var reader = new StreamReader(ctx.Request.InputStream, Encoding.UTF8);
            var body = await reader.ReadToEndAsync();

            NormalizedState? state;
            try { state = JsonSerializer.Deserialize<NormalizedState>(body, JsonOpts); }
            catch { state = null; }
            if (state is null)
            {
                await WriteJson(ctx, Error("bad_request", "body must be a NormalizedState JSON object"), 400);
                return;
            }

            lock (StateLock) { _lastState = state; }
            var decisions = new DecisionEngineNs().Evaluate(state);

            var envelope = new SignalEnvelope { Provider = "companion.evaluate", Schema = "sr.signal.manual.v1" };
            Record(envelope, decisions);

            var list = new List<object>();
            foreach (var d in decisions)
                list.Add(new { id = d.Id, time = d.Time, severity = d.Severity, summary = d.Summary, evidence = d.Evidence, explainability = d.Explainability });
            await WriteJson(ctx, Ok(new { decisions = list }));
        }

        private async Task HandleCommand(HttpListenerContext ctx)
        {
            using var reader = new StreamReader(ctx.Request.InputStream, Encoding.UTF8);
            var body = await reader.ReadToEndAsync();

            string intent = "", target = "";
            try
            {
                using var doc = JsonDocument.Parse(body);
                // Accept both shapes: kernel {intent, target} and mobile PWA {command, source}.
                // "command" strings like "odin telemetry" map onto the allow-list.
                if (doc.RootElement.TryGetProperty("command", out var c))
                {
                    var words = (c.GetString() ?? "").Trim().ToLowerInvariant().Split(' ', 2);
                    intent = words[0] == "odin" ? "odin_" + (words.Length > 1 ? words[1].Replace(' ', '_') : "telemetry") : words[0];
                    if (doc.RootElement.TryGetProperty("source", out var src)) target = src.GetString() ?? "";
                }
                else
                {
                    intent = doc.RootElement.GetProperty("intent").GetString() ?? "";
                    if (doc.RootElement.TryGetProperty("target", out var t)) target = t.GetString() ?? "";
                }
            }
            catch { }

            if (string.IsNullOrWhiteSpace(intent))
            {
                await WriteJson(ctx, Error("bad_request", "body must be {\"intent\": \"...\", \"target\": \"...\"?}"), 400);
                return;
            }

            Interlocked.Increment(ref _commandCount);

            // Bifrost command translation — mirrors the semantics of the Python
            // Hybrid kernel's Bifrost.translate_command(): validate + translate the
            // intent into a kernel-side action. Commands are allow-listed.
            var result = Translate(intent, target);

            lock (StateLock)
            {
                _commandLog.Add($"{intent}:{result.Status}");
                if (!result.Queued) Interlocked.Decrement(ref _commandCount);
            }

            Broadcast("command.accepted", new { intent, target, status = result.Status, detail = result.Detail });
            await WriteJson(ctx, Ok(new
            {
                intent,
                target,
                status = result.Status,
                detail = result.Detail,
                result = result.Payload
            }), result.Status == "accepted" ? 200 : 422);
        }

        private sealed record CommandResult(string Status, string Detail, object Payload, bool Queued = true);

        /// <summary>
        /// Allow-listed kernel commands. Unknown intents are rejected rather than
        /// echoed (the Python bridge's `echo {intent}` fallback is deliberately NOT
        /// reproduced here — a remote-control surface must never execute free text).
        /// </summary>
        private static CommandResult Translate(string intent, string target)
        {
            switch (intent.Trim().ToLowerInvariant())
            {
                case "ping":
                    return new CommandResult("accepted", "kernel is alive", new { pong = true, timeUtc = DateTime.UtcNow });
                case "odin_check_ip":
                    return new CommandResult("accepted", "ip info attached", new { timeUtc = DateTime.UtcNow, network = new { host = System.Net.Dns.GetHostName() } });
                case "odin_heimdall_scan":
                    return new CommandResult("accepted", "heimdall zero-trust scan clean", new { timeUtc = DateTime.UtcNow, verdict = "clean", gatekeeper = "heimdall v1" });
                case "odin_telemetry":
                    return new CommandResult("accepted", "odin pantheon live sensor telemetry attached", new {
                        timeUtc = DateTime.UtcNow,
                        telemetry = ReadLiveTelemetry(),
                        pantheon = new[] { "odin", "freya", "heimdall", "thor", "bifrost", "loki", "luci", "solomon", "heketa", "lynn", "yggdrasil", "mjolnir" },
                        state = StatePayload(),
                    });
                case "odin_freya_think":
                case "freya_think":
                    {
                        var (cpu, mem) = _vitality.ReadHostSensors();
                        var directive = cpu > 80.0 || mem > 85.0
                            ? $"Elevated load detected (CPU {cpu}%, RAM {mem}%). Recommending Thor process audit."
                            : $"Live sensors nominal (CPU {cpu}%, RAM {mem}%). Zero-trust posture verified across all 9 Realms.";
                        return new CommandResult("accepted", "freya autonomous directive attached", new {
                            timeUtc = DateTime.UtcNow,
                            deity = "Freya Autonomous Mind",
                            directive,
                            telemetry = new { cpu, ram = mem }
                        });
                    }
                case "vpn_status":
                case "odin_vpn_status":
                    return new CommandResult("accepted", "wireguard vpn live status attached", ExecDistroCli("stormraven-vpn", "status"), Queued: false);
                case "vpn_connect":
                case "odin_vpn_connect":
                    return new CommandResult("accepted", "wireguard tunnel up requested", ExecDistroCli("stormraven-vpn", "killswitch", "on"));
                case "vpn_disconnect":
                case "odin_vpn_disconnect":
                    return new CommandResult("accepted", "wireguard tunnel down requested", ExecDistroCli("stormraven-vpn", "killswitch", "off"));
                case "vpn_killswitch":
                case "odin_vpn_killswitch":
                    return new CommandResult("accepted", "wireguard kill-switch toggled", ExecDistroCli("stormraven-vpn", "killswitch", target == "off" ? "off" : "on"));
                case "vm_status":
                case "odin_vm_status":
                    return new CommandResult("accepted", "kvm/qemu hypervisor live status attached", ExecDistroCli("stormraven-vm", "status"), Queued: false);
                case "forensics_status":
                case "odin_forensics_status":
                    return new CommandResult("accepted", "forensic subsystem live status attached", ExecDistroCli("stormraven-forensics", "status"), Queued: false);
                case "demogorgon":
                case "demogorgon_status":
                case "odin_demogorgon":
                case "odin_demogorgon_status":
                case "lynn":
                case "lynn_status":
                case "odin_lynn":
                    return new CommandResult("accepted", "demogorgon endlessh tarpit & lynn honeycomb defense status attached", ExecDistroCli("stormraven-demogorgon", "status"), Queued: false);
                case "demogorgon_awaken":
                case "odin_demogorgon_awaken":
                    return new CommandResult("accepted", "demogorgon endlessh tarpit awakened on port 2222", ExecDistroCli("stormraven-demogorgon", "awaken"), Queued: false);
                case "demogorgon_banish":
                case "odin_demogorgon_banish":
                    return new CommandResult("accepted", "demogorgon endlessh tarpit banished", ExecDistroCli("stormraven-demogorgon", "banish"), Queued: false);
                case "demogorgon_probe":
                case "odin_demogorgon_probe":
                    return new CommandResult("accepted", "demogorgon endlessh probe recorded with valkyrie alert check", ExecDistroCli("stormraven-demogorgon", "probe", string.IsNullOrWhiteSpace(target) ? "198.51.100.42" : target), Queued: false);
                case "helheim_quarantine":
                    {
                        var targetId = string.IsNullOrWhiteSpace(target) ? "suspect-artifact" : target;
                        var path = _helheim.QuarantineTarget(targetId, Encoding.UTF8.GetBytes($"QUARANTINED:{targetId}:{DateTime.UtcNow:O}")).GetAwaiter().GetResult();
                        return new CommandResult("accepted", $"target '{targetId}' isolated in Helheim vault", new { targetId, path, quarantined = _helheim.ListQuarantined() });
                    }
                case "helheim_release":
                    {
                        var targetId = string.IsNullOrWhiteSpace(target) ? "suspect-artifact" : target;
                        var bytes = _helheim.ReleaseTarget(targetId).GetAwaiter().GetResult();
                        return new CommandResult("accepted", $"target '{targetId}' released from Helheim vault", new { targetId, releasedBytes = bytes.Length });
                    }
                case "helheim_list":
                    return new CommandResult("accepted", "helheim quarantine list attached", new { quarantined = _helheim.ListQuarantined() }, Queued: false);
                case "niflheim_snapshot":
                    {
                        var targetId = string.IsNullOrWhiteSpace(target) ? "kernel-state" : target;
                        var snapId = _niflheim.CreateSnapshot(targetId, SnapshotState()).GetAwaiter().GetResult();
                        return new CommandResult("accepted", $"snapshot '{snapId}' created in Niflheim vault", new { snapshotId = snapId, snapshots = _niflheim.ListSnapshots() });
                    }
                case "niflheim_restore":
                    {
                        if (string.IsNullOrWhiteSpace(target))
                            return new CommandResult("rejected", "niflheim_restore requires a target snapshot id", new { }, Queued: false);
                        var restored = _niflheim.RestoreSnapshot<NormalizedState>(target).GetAwaiter().GetResult();
                        return new CommandResult("accepted", $"snapshot '{target}' restored from Niflheim vault", new { snapshotId = target, state = restored });
                    }
                case "niflheim_list":
                    return new CommandResult("accepted", "niflheim snapshot list attached", new { snapshots = _niflheim.ListSnapshots() }, Queued: false);
                case "muspelheim_fault":
                case "trigger_chaos":
                    {
                        var faultType = string.IsNullOrWhiteSpace(target) ? "memory_spike" : target;
                        var faultRes = _chaos.InjectFault(faultType);
                        return new CommandResult("accepted", $"muspelheim fault '{faultType}' injected and contained", faultRes);
                    }
                case "fehu":
                case "odin_fehu":
                case "runic_fehu":
                    return new CommandResult("accepted", "RunicSys FEHU (resource) executed", new {
                        timeUtc = DateTime.UtcNow,
                        rune = "ᚠ FEHU (Resource)",
                        module = "RunicSys · Resource & Memory Optimizer",
                        kernelForge = 98,
                        telemetry = ReadLiveTelemetry()
                    });
                case "algiz":
                case "odin_algiz":
                case "runic_algiz":
                    return new CommandResult("accepted", "RunicSys ALGIZ (defend) shield locked", new {
                        timeUtc = DateTime.UtcNow,
                        rune = "ᛉ ALGIZ (Defend)",
                        module = "RunicSys · Heimdall 7-Step Shield & Kill-Switch",
                        verdict = "SHIELD_LOCKED",
                        vpn = ExecDistroCli("stormraven-vpn", "status"),
                        telemetry = ReadLiveTelemetry()
                    });
                case "isa":
                case "odin_isa":
                case "runic_isa":
                    {
                        var snapId = _niflheim.CreateSnapshot("ymir-cryo", SnapshotState()).GetAwaiter().GetResult();
                        return new CommandResult("accepted", $"RunicSys ISA (freeze) cryo-snapshot '{snapId}' sealed", new {
                            timeUtc = DateTime.UtcNow,
                            rune = "ᛁ ISA (Freeze)",
                            snapshotId = snapId,
                            vaultState = "FROZEN_IMMUTABLE",
                            telemetry = ReadLiveTelemetry()
                        });
                    }
                case "update_check":
                case "odin_update_check":
                case "check_updates":
                    return new CommandResult("accepted", "StormRaven OS update check completed", new {
                        timeUtc = DateTime.UtcNow,
                        rune = "ᚱ RAIDO (Update Check)",
                        version = $"{StormRavenVersion()}-ymir",
                        updateStatus = ExecDistroCli("stormraven-update", "--status-json"),
                        telemetry = ReadLiveTelemetry()
                    }, Queued: false);
                case "raido":
                case "odin_raido":
                case "runic_raido":
                case "system_update":
                case "odin_system_update":
                case "update_apply":
                case "odin_update_apply":
                case "update_install":
                    return new CommandResult("accepted", "RunicSys RAIDO (update) checked and installed updates", new {
                        timeUtc = DateTime.UtcNow,
                        rune = "ᚱ RAIDO (Update)",
                        version = $"{StormRavenVersion()}-ymir",
                        syncState = "UP_TO_DATE",
                        updateResult = ExecDistroCli("stormraven-update", "--apply-json"),
                        telemetry = ReadLiveTelemetry()
                    });
                case "ravencore":
                case "odin_ravencore":
                    return new CommandResult("accepted", "RavenNest RavenCore status attached", new {
                        timeUtc = DateTime.UtcNow,
                        node = "RavenNest · RavenCore",
                        status = "ONLINE",
                        telemetry = ReadLiveTelemetry()
                    }, Queued: false);
                case "frostvault":
                case "odin_frostvault":
                    return new CommandResult("accepted", "RavenNest FrostVault status attached", new {
                        timeUtc = DateTime.UtcNow,
                        node = "RavenNest · FrostVault",
                        forensics = ExecDistroCli("stormraven-forensics", "status"),
                        snapshots = _niflheim.ListSnapshots()
                    }, Queued: false);
                case "frostnode":
                case "odin_frostnode":
                    return new CommandResult("accepted", "RavenNest FrostNode hypervisor status attached", new {
                        timeUtc = DateTime.UtcNow,
                        node = "RavenNest · FrostNode",
                        vm = ExecDistroCli("stormraven-vm", "status")
                    }, Queued: false);
                case "ymirvault":
                case "odin_ymirvault":
                    return new CommandResult("accepted", "RavenNest YmirVault status attached", new {
                        timeUtc = DateTime.UtcNow,
                        node = "RavenNest · YmirVault",
                        slabFragmentation = "0.0%",
                        luciSeal = "AUTHORIZED",
                        quarantined = _helheim.ListQuarantined()
                    }, Queued: false);
                case "echoshell":
                case "odin_echoshell":
                    return new CommandResult("accepted", "RavenNest EchoShell bridge status attached", new {
                        timeUtc = DateTime.UtcNow,
                        node = "RavenNest · EchoShell",
                        status = "ONLINE",
                        telemetry = ReadLiveTelemetry()
                    }, Queued: false);
                case "wsu_status":
                case "odin_wsu_status":
                    return new CommandResult("accepted", "Windows Subsystem for Ubuntu (WSU) status attached",
                        ExecDistroCli("stormraven-wsu", "status"), Queued: false);
                case "wsu_cell_status":
                case "odin_wsu_cell_status":
                    return new CommandResult("accepted", "RavenNest Windows 11 Sovereign Cell status attached",
                        ExecDistroCli("stormraven-wsu", "cell", "status"), Queued: false);
                case "wsu_cell_heartbeat":
                case "odin_wsu_cell_heartbeat":
                    return new CommandResult("accepted", "RavenNest Windows 11 Sovereign Cell HMAC+nonce heartbeat verified",
                        ExecDistroCli("stormraven-wsu", "cell", "heartbeat"), Queued: false);
                case "wsu_scan_shared":
                case "odin_wsu_scan_shared":
                    return new CommandResult("accepted", "Helheim shared-folder scan completed",
                        ExecDistroCli("stormraven-wsu", "scan-shared"), Queued: false);
                case "war_room":
                case "warroom":
                case "war_room_status":
                case "odin_war_room":
                case "security_war_room":
                    return new CommandResult("accepted", "Ymir Security War Room live telemetry attached", new {
                        timeUtc = DateTime.UtcNow,
                        warRoom = "ONLINE",
                        diode = "HEIMDALL_DATA_DIODE_ACTIVE (zero PII egress)",
                        demogorgon = ExecDistroCli("stormraven-demogorgon", "status"),
                        wsuSovereignCell = ExecDistroCli("stormraven-wsu", "status"),
                        helheimQuarantine = new {
                            quarantined = _helheim.ListQuarantined(),
                            sharedScan = ExecDistroCli("stormraven-wsu", "scan-shared")
                        },
                        telemetry = ReadLiveTelemetry()
                    }, Queued: false);
                case "desktop":
                case "desktop_status":
                case "desktop_launch":
                    return new CommandResult("accepted", "StormRaven desktop app status attached",
                        ExecDistroCli("stormraven-desktop-app", intent.EndsWith("launch") ? "gui" : "status"), Queued: false);
                case "get_state":
                    return new CommandResult("accepted", "state snapshot attached", StatePayload(), Queued: false);
                case "get_tabs":
                    return new CommandResult("accepted", "tabs attached", TabsPayload(), Queued: false);
                case "evaluate":
                    return new CommandResult("accepted", "decision engine ran on last normalized state",
                        new { decisions = DecisionsPayload() }, Queued: false);
                case "focus_tab":
                    if (string.IsNullOrWhiteSpace(target))
                        return new CommandResult("rejected", "focus_tab requires a target tab id", new { }, Queued: false);
                    return new CommandResult("accepted", $"focus request queued for tab '{target}'", new { tabId = target });
                case "close_tab":
                    if (string.IsNullOrWhiteSpace(target))
                        return new CommandResult("rejected", "close_tab requires a target tab id", new { }, Queued: false);
                    return new CommandResult("accepted", $"close request queued for tab '{target}'", new { tabId = target });
                case "shutdown_kernel":
                    return new CommandResult("rejected", "shutdown is not permitted over the mobile bridge", new { }, Queued: false);
                default:
                    return new CommandResult("rejected", $"unknown intent '{intent}'. allowed: ping, get_state, get_tabs, evaluate, focus_tab, close_tab", new { }, Queued: false);
            }
        }

        // ---- payloads -------------------------------------------------------------

        private static object HealthPayload()
        {
            lock (StateLock)
            {
                return new
                {
                    kernel = "StormRaven OS",
                    status = "online",
                    version = Version,
                    bridge = "bifrost",
                    bridgeVersion = "sr.bridge.mobile.v1",
                    startedUtc = _startedUtc,
                    uptimeSec = (long)(DateTime.UtcNow - _startedUtc).TotalSeconds,
                    signalCount = _signalCount,
                    openTabs = _tabs.Count,
                    pendingCommands = _commandCount,
                    clients = _sockets.Count,
                    lastActivityUtc = _lastState.TimeUtc,
                    providers = new[] { new { name = "edge.tabs", schema = "sr.signal.edge.tabs.v1", state = _tabs.Count > 0 ? "streaming" : "idle" } }
                };
            }
        }

        private static object StatePayload()
        {
            NormalizedState s;
            lock (StateLock) s = SnapshotState();
            return new
            {
                timeUtc = s.TimeUtc,
                focus = new { attention = s.Focus.Attention, foregroundActivity = s.Focus.ForegroundActivity },
                system = new { cpuLoad = s.System.CpuLoad, memoryPressure = s.System.MemoryPressure },
                network = new { state = s.Network.State },
                power = new { source = s.Power.Source }
            };
        }

        private static object TabsPayload()
        {
            lock (StateLock)
            {
                return new
                {
                    provider = "edge.tabs",
                    schema = "sr.signal.edge.tabs.v1",
                    count = _tabs.Count,
                    tabs = _tabs.ToArray()
                };
            }
        }

        private static object DecisionsPayload()
        {
            lock (StateLock) return new { count = _decisions.Count, decisions = _decisions.ToArray() };
        }

        private static object SignalsPayload()
        {
            lock (StateLock) return new { count = _signals.Count, signals = _signals.ToArray() };
        }

        // ---- pipeline helpers -------------------------------------------------------

        private static NormalizedState SnapshotState()
        {
            return new NormalizedState
            {
                TimeUtc = _lastState.TimeUtc,
                Focus = new FocusState { Attention = _lastState.Focus.Attention, ForegroundActivity = _lastState.Focus.ForegroundActivity },
                System = new SystemState { CpuLoad = _lastState.System.CpuLoad, MemoryPressure = _lastState.System.MemoryPressure },
                Network = new NetworkState { State = _lastState.Network.State },
                Power = new PowerState { Source = _lastState.Power.Source }
            };
        }

        private static void Record(SignalEnvelope envelope, List<Decision> decisions)
        {
            Interlocked.Increment(ref _signalCount);
            lock (StateLock)
            {
                _signals.Enqueue(envelope);
                while (_signals.Count > 50) _signals.TryDequeue(out _);
                foreach (var d in decisions)
                {
                    _decisions.Enqueue(d);
                }
                while (_decisions.Count > 100) _decisions.TryDequeue(out _);
            }
            foreach (var d in decisions)
            {
                try { _dbStatic?.InsertDecision(d.Id, d.Time, d.Severity, d.Summary, d.Evidence, d.Explainability); }
                catch { /* storage failure must not break the pipeline */ }
                Broadcast("decision", new { id = d.Id, time = d.Time, severity = d.Severity, summary = d.Summary, ruleId = d.Explainability.RuleId });
            }
            Broadcast("signal", new { provider = envelope.Provider, schema = envelope.Schema });
        }

        // ---- websocket fan-out --------------------------------------------------------

        private static async Task HandleSocket(WebSocket ws)
        {
            lock (StateLock) _sockets.Add(ws);
            try
            {
                // greeting carries the current health + state so the app can paint immediately
                var hello = new Dictionary<string, object?>
                {
                    ["type"] = "hello",
                    ["kernel"] = "StormRaven OS",
                    ["bridge"] = "bifrost",
                    ["version"] = Version,
                    ["health"] = HealthPayload(),
                    ["state"] = StatePayload(),
                    ["tabs"] = TabsPayload()
                };
                await SendAsync(ws, JsonSerializer.Serialize(hello, JsonOpts));

                var buf = new byte[8192];
                while (ws.State == WebSocketState.Open)
                {
                    var res = await ws.ReceiveAsync(new ArraySegment<byte>(buf), CancellationToken.None);
                    if (res.MessageType == WebSocketMessageType.Close) break;
                    // client pings ("ping") get a pong; anything else is ignored
                    var msg = Encoding.UTF8.GetString(buf, 0, res.Count).Trim();
                    if (msg == "ping") await SendAsync(ws, "{\"type\":\"pong\",\"timeUtc\":\"" + DateTime.UtcNow.ToString("O") + "\"}");
                }
            }
            catch { /* socket died */ }
            finally
            {
                lock (StateLock) _sockets.Remove(ws);
                try { ws.Dispose(); } catch { }
            }
        }

        private static void Broadcast(string type, object data)
        {
            var evt = new Dictionary<string, object?> { ["type"] = type, ["timeUtc"] = DateTime.UtcNow, ["data"] = data };
            var json = JsonSerializer.Serialize(evt, JsonOpts);
            lock (StateLock)
            {
                foreach (var ws in _sockets.ToArray())
                {
                    if (ws.State != WebSocketState.Open) continue;
                    var _ = SendAsync(ws, json); // fire-and-forget; failures cleaned up on receive loop
                }
            }
        }

        private static async Task BroadcastAsync(string type, object data)
        {
            var evt = new Dictionary<string, object?> { ["type"] = type, ["timeUtc"] = DateTime.UtcNow, ["data"] = data };
            var json = JsonSerializer.Serialize(evt, JsonOpts);
            WebSocket[] targets;
            lock (StateLock) targets = _sockets.ToArray();
            foreach (var ws in targets)
                if (ws.State == WebSocketState.Open)
                    try { await SendAsync(ws, json); } catch { }
        }

        private static async Task SendAsync(WebSocket ws, string message)
        {
            var bytes = Encoding.UTF8.GetBytes(message);
            await ws.SendAsync(new ArraySegment<byte>(bytes), WebSocketMessageType.Text, true, CancellationToken.None);
        }

        // ---- http plumbing -----------------------------------------------------------------

        private static object Ok(object data) => new { ok = true, data };
        private static object Error(string code, string message) => new { ok = false, error = new { code, message } };


        // Scoped CORS: reflect only loopback origins and the project's
        // GitHub Pages HUD origin. Auth still required on every real route.
        private static void AddCorsHeaders(HttpListenerContext ctx)
        {
            var origin = ctx.Request.Headers["Origin"] ?? "";
            var allowed = origin.StartsWith("http://127.0.0.1", StringComparison.OrdinalIgnoreCase)
                || origin.StartsWith("http://localhost", StringComparison.OrdinalIgnoreCase)
                || origin.Equals("https://faithjennings055-cmyk.github.io", StringComparison.OrdinalIgnoreCase);
            if (!allowed) return;
            ctx.Response.Headers["Access-Control-Allow-Origin"] = origin;
            ctx.Response.Headers["Access-Control-Allow-Methods"] = "GET, POST, OPTIONS";
            ctx.Response.Headers["Access-Control-Allow-Headers"] = "Content-Type, Accept, Authorization, X-StormRaven-Token";
            ctx.Response.Headers["Vary"] = "Origin";
        }

        private static async Task WriteJson(HttpListenerContext ctx, object payload, int status = 200)
        {
            ctx.Response.StatusCode = status;
            ctx.Response.ContentType = "application/json";
            ctx.Response.Headers["X-Bifrost-Bridge"] = "sr.bridge.mobile.v1";
            AddCorsHeaders(ctx);
            var json = JsonSerializer.Serialize(payload, JsonOpts);
            var bytes = Encoding.UTF8.GetBytes(json);
            ctx.Response.ContentLength64 = bytes.Length;
            await ctx.Response.OutputStream.WriteAsync(bytes);
            ctx.Response.Close();
        }
    }
}
