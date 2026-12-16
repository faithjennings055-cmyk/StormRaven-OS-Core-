# StormRaven Tech Support Agents

Nine realm agents + Zulu orchestrator, imported from the operator's agent
export and re-hosted in this repo (GitHub only; dynamic services via the
local gateway). Each realm agent owns tech support for its realm; Zulu routes,
Heimdall gates privileged actions, Loki logs to Jotunheim.

| Realm | Owner | Scope |
|---|---|---|
| Asgard | Odin + Heimdall | boot failure, verified boot, module signing, kernel panic, root of trust |
| Midgard | Thor | live session, overlay full, apps not persisting, clock/apt, networking in live USB |
| Alfheim | Freya | UI bugs, palette, webapp, GitHub Pages, downloads page |
| Svartalfheim | Bifrost + Jörmungandr | drivers, USB flashing, disk target selection, ISO build |
| Jotunheim | Loki + Muninn | logs, audit trail, telemetry gaps, network map |
| Niflheim | Mjolnir + Freyja | backup, restore, Soul-Bind verify, vault unlock |
| Vanaheim | Hella | scheduled jobs, clock drift, timers, updates |
| Muspelheim | Thor + Stormbreaker | performance, thermals, GPU, load, crashes under load |
| Helheim | Heimdall + Heketa | malware suspicion, quarantine, CVE alerts, suspicious process |

Machine-readable routing: `registry.json`. Router: `StormRaven.Python/tech_support.py`.
