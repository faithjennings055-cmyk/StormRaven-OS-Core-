# Memory index

This file is your hand-written index of durable memory. The harness injects it
into your system prompt every turn, so keep it a lean, high-signal table of
contents — not a store. Bodies are NOT auto-loaded; when an index line looks
relevant, open that file with your read tool.

When you learn something durable, write the fact to its own `.md` file under
`.memory/` and add ONE pointer line here in the form:

    - [Title](relative/path.md) — one-line hook describing when to open it

Start each topic file with `name:` / `description:` frontmatter so this index
can be regenerated from the files themselves. Lay files out as
`projects/<slug>/<topic>.md`, `feedback/<topic>.md`, or `reference/<topic>.md`.

Behavior rules (how you should act) belong in `soul.md`, not here — memory
records what happened, soul defines how you behave.

**Persist your changes.** After editing `soul.md` or anything under `.memory/`,
commit and push so it survives a sandbox restart:

    git add -A && git commit -m "update memory" && git push

- [StormRaven v3.9.0](projects/stormraven/v390.md) — Tech specs and status of the v3.9.0 ISO release (verified 2026-11-03)
- [StormRaven v3.9.0 32-bit & iOS](projects/stormraven/v390-32bit-ios.md) — Deliverables for the 32-bit x86 and signed iOS releases (verified 2026-11-12)
- [Proactive Run 2026-11-12](proactive/2026-11-12.md) — Checked iOS build status, monitored Reverse WSL proposal, and added architecture skill.
- [Proactive Run 2026-11-14](proactive/2026-11-14.md) — Verified iOS profiles and improved DevBox setup validation.
- [Proactive Run 2026-11-15 Audit](proactive/2026-11-15-audit.md) — Verified iOS profiles and fixed DevBox checksum mismatch.
- [Proactive Run 2026-11-16](proactive/2026-11-16.md) — Pivoted Reverse WSL to WinPodX for better passthrough and setup.
- [Proactive Run 2026-11-16 PM](proactive/2026-11-16-pm.md) — Reviewed WinPodX delivery; decided no nudge needed.
- [Reverse WSL](projects/stormraven/reverse-wsl.md) — Headless KVM and WinPodX architecture for Windows apps on StormRaven OS.
- [Sovereign MDM Hub](projects/stormraven/mdm-hub.md) — Fleet management hub for profiles and setup scripts.
- [Express Static Delivery](reference/express-static.md) — Using express.static over res.sendFile for assets.
- [Proactive Run 2026-11-19](proactive/2026-11-19.md) — Audit of StormRaven v3.9.0 stability and investigation of Windows ISO boot issues.
