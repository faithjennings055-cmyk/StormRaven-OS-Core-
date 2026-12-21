# StormRaven Mobile — Link + Full Architecture

Decision date: 2026-12-21 (Luci: "The apps should be a mobile link version and a full os version.")
Status: design only. No new app code in this pass; nothing here is compiled or shipped.

## Recommendation: ONE app per platform, TWO modes

Ship `StormRaven` (iOS) and `StormRaven` (Android), each opening to a mode choice:

- **Link** — companion to the user's own StormRaven machine. Token auth
  (`X-StormRaven-Token`), LAN or Tailscale, gateway loopback-only by default and
  explicitly opted into LAN by the owner. HUD telemetry the gateway actually returns,
  allowlisted user-initiated commands, decisions/log view.
- **Full** — standalone StormRaven environment inside the app. No gateway, no account,
  offline. Ymir HUD, Nine Realms as real local spaces, local files/notes/tools.

Modes are switchable any time; Full works with zero setup, Link is added by entering
address + token. First launch defaults to Full, never to a dead connection screen.

### Why not two separate store listings per platform
1. **Review risk.** Apple Guideline 4.3 (duplicate/spam apps) and 4.2 (minimum
   functionality), and Play's Repetitive Content policy, both punish near-identical
   listings from one developer. Link-alone is the weakest submission of the four:
   a reviewer with no StormRaven machine sees empty screens (Apple 2.1 / Play Broken
   Functionality). **Full mode inside the same app solves the reviewer dead-screen
   problem** — the reviewer gets a complete working app with no hardware, no demo
   credentials, no fake telemetry.
2. **Maintenance.** Four listings = four reviews, screenshots, privacy labels, version
   trains, crash queues, and (Play, new personal account) potentially the closed-test
   burden argued per app. One codebase per platform already shares HUD, realms, tools.
3. **Users.** One install, one icon, upgrade path Full -> Link when they get a machine.
   Separate "OS" listing also invites the claim we must not make (see limits).
4. If Luci still wants separate listings, the split is a build-flavour flag later —
   design the modes as modules now so that door stays open. Do not pay the review cost
   before there are users asking for it.

## Honest platform limits (non-negotiable, state them in-app and in listings)

An app **cannot replace the phone's operating system or kernel** on iOS or Android,
and no store listing may say it does. No kernel, no drivers, no other apps' data,
no system-wide firewall/VPN (without separate entitlements we are not seeking),
no arbitrary background daemon.

| Capability | iOS | Android |
|---|---|---|
| Replace OS/kernel/boot | No | No (that would be a custom ROM, a different project, per-device) |
| Default shell / home screen | **No.** No launcher, no default-shell API | **Yes, closest to full-OS feel:** launcher via `HOME` + `DEFAULT` intent categories; user must choose it as default home app. App drawer, realms as home screens, shortcuts. Widget hosting (`AppWidgetHost`) is possible but a large, fiddly surface — phase 3, not v1. `QUERY_ALL_PACKAGES` is a Play-restricted permission needing a declaration (launchers are a recognised use, verify current policy at submission); a `<queries>` LAUNCHER intent covers launchable apps with far less risk — prefer that |
| Home/lock surface | Widgets (WidgetKit), Live Activities (time-boxed, not a permanent HUD), Shortcuts/App Intents, Control Center controls, Focus filters | Widgets, Quick Settings tile, shortcuts, launcher (above) |
| Filesystem | Own sandbox + user-picked files (document picker) + iCloud/Files exposure via File Provider. Realms = sandbox folders, honestly labelled | Own app storage + Storage Access Framework picks + MediaStore. No all-files access (`MANAGE_EXTERNAL_STORAGE` would be a policy fight we would lose) |
| Background execution | Opportunistic `BGAppRefreshTask`, silent push only with a server; no persistent daemon, WebSocket dies in background | WorkManager periodic (15-min floor, deferrable), foreground service only for a visible user-started task with a notification; Doze applies |
| Shell / terminal | **No arbitrary shell.** Apple 2.5.2: no downloading/interpreting code that changes app functionality; no `fork/exec` of system tools. A console must be an in-app interpreter over a fixed allowlist of built-in commands | No root, no other apps; Play dynamic-code rules bar downloading executable code outside Play. Same allowlisted in-app console. (Termux-style environments are a policy minefield and not this product) |
| Device telemetry | Battery level/state, storage totals, thermal state, network type — limited, no CPU/RAM per-process, no other apps | Battery, storage, RAM totals, network — broader, still no other apps' internals |
| Link commands | Allowlisted, user-initiated, confirmed, to the user's own token-authed machine only | Same |

"Full" therefore means: **the complete StormRaven environment that a phone app is
allowed to be** — HUD, realms, files, tools, journal, offline — not a kernel.
On Android the launcher makes it the phone's face; on iOS widgets/Shortcuts are the surface.

## Edition matrix — exists vs must-build (verified 2026-12-21)

Core `faithjennings055-cmyk/StormRaven-OS-Core-` main `f437ffd`.

| Platform | Link | Full |
|---|---|---|
| iOS (SwiftUI `ios/StormRavenCompanion`, `com.stormraven.companion`) | **Exists as source, unproven.** Real Bifrost client (Status/Tabs/Decisions/Console/Link). PR #154 open at `9752ec0`: token in Keychain, `X-StormRaven-Token` REST+WS, local-network/ATS/privacy manifest, 4.0.4. **Not compiled** (only Vercel check green), not merged, missing AppIcon, bundle-ID conflict with workflow default, CI/Xcode 26 gap, fresh signing by Luci only | **Must build.** No offline mode, no local realms/files/tools, no widgets. Empty states today |
| Android | **Nothing.** 0 Manifest/Kotlin/Gradle anywhere; archived MAUI skeleton only. Must build | **Nothing.** Must build; launcher decision gates scope |
| PWA (`app/`, PR #152 open at `d7cfcf4`, other team) | Interim Link surface (Ymir HUD revamp in #152, token, real `/health` only). Installable to home screen today, $0 | Partial/interim only: cached shell possible, but iOS PWA storage can be evicted, no widgets/launcher, push needs a server. **Interim bridge, not the product.** Do not wrap it as the store app (Apple 4.2) |
| Desktop StormRaven | The gateway/machine Link connects to. Loopback default; LAN is owner opt-in + token | n/a |

## Shared design (so Link and Full are not two apps in a trench coat)

- One HUD/realm UI over a `StormRavenSource` interface: `LocalEngine` (Full) and
  `GatewayClient` (Link). Every tile declares its source and shows UNKNOWN/offline
  rather than invented values. Sample/demo data, if any, is labelled SAMPLE on screen.
- Realms map to real local functions, not decoration. Proposed v1 (Luci to confirm):
  Ásgarðr = HUD/home, Miðgarðr = workspace notes/files, Niflheimr = encrypted vault
  (platform keystore: iOS Keychain/CryptoKit, Android Keystore — standard AES-GCM/
  ChaCha20-Poly1305, no invented crypto claims), Jötunheimr = journal/Akashic log,
  Niðavellir = tools (hash calculator, password/passphrase generator, QR, unit/convert,
  checklist), Álfheimr = docs/reader, Helheimr = quarantine/trash for local files,
  Svartálfaheimr = Link/network settings, Múspellheimr = console (allowlisted built-ins).
  Cut any realm that has no real function at ship time rather than faking it.
- Console allowlist (Full): `help status realms ls cat hash uuid date clear` over local
  data only. Link console: only commands the gateway allowlists, confirmed before send.
- No account, no analytics, no developer server in v1. Token in Keychain/Keystore,
  sent only to the address the user entered. Cleartext LAN HTTP warned in-app;
  Tailscale/HTTPS preferred and documented.
- Palette `#07030a / #06b6d4 / #a855f7`, StormRaven one word, exact Norse names.

## Notifications reality

A local gateway alone **cannot push to a closed phone app**. APNs/FCM require a server
holding the device push token and the developer's APNs key / Firebase credentials —
credentials that must never ship inside the app or be handed to every user's gateway.

Options, in order of recommendation:
1. **v1 — local only ($0, private).** Foreground WebSocket while open; background
   polling (iOS BGAppRefresh opportunistic, Android WorkManager 15-min floor) raising
   *local* notifications on state change. Honest wording: "checks periodically", never
   "instant alerts". Android optional user-started foreground service for a live watch.
2. **Self-hosted ntfy (or similar) bridge.** User's own gateway posts to their ntfy
   topic; ntfy's app/server handles APNs/FCM. Sovereign, no StormRaven server, but a
   second app and setup burden. Good power-user doc, not v1 code.
3. **Hosted StormRaven relay.** Real push, but a server to run, pay for, secure, and
   disclose in privacy labels; push tokens + metadata leave the user's network.
   Against the zero-trust/self-hosted posture unless Luci explicitly chooses it.
4. Never: embedding APNs/FCM server credentials in app or gateway, silent-push abuse,
   or claiming push in a listing before it exists.

## Phases and rough effort

Effort = focused developer-days for code+test, excluding store review waits and
Luci-only account steps. Estimates, not commitments; compile gates come first.

| Phase | Work | Effort | Gate |
|---|---|---|---|
| 0. Prove iOS compiles | One `macos-26` CI build of PR #154 (workflow edit is its own approved PR), AppIcon, one bundle ID | 1-2 d + CI loops | **Do not merge #154 uncompiled.** Luci: fresh ASC API key, confirm team/bundle ID |
| 1. iOS Full v1 | Mode chooser, LocalEngine, HUD (real device facts only), realms as local spaces, notes/files, tools, allowlisted console, journal | 8-14 d | Internal TestFlight (no review) |
| 2. iOS Link hardening | Test against a real gateway on LAN + Tailscale, offline/UNKNOWN states, local notifications | 3-5 d | Luci's machine reachable for test |
| 3. iOS surface | Widgets, Shortcuts/App Intents; Live Activity only for a real timed task | 4-7 d | External TestFlight / App Store submission |
| 4. Android v1 (Kotlin/Compose) | Same modes: Full first, then Link; signed AAB/APK, target API 36 | 12-20 d | **Luci approves Kotlin build.** $0 signed APK on GitHub Releases first; Play $25 + 12 testers/14 days only when he decides |
| 5. Android launcher | HOME intent, app drawer, realms home, defaults flow; widgets later | 6-12 d (+6-10 for widget hosting) | **Luci yes/no.** Biggest full-OS feel, biggest support surface (every OEM quirk becomes our bug) |
| 6. Push (optional) | ntfy doc, or relay if chosen | 1 d doc / 8-15 d + running costs relay | Luci decision |

Sequence note: iOS first because Link source exists and Luci has the Apple account;
Android Full is a clean-room build informed by iOS, not a port of uncompiled Swift.

## Store positioning (review-safe)

Say: "StormRaven environment", "StormRaven launcher" (Android, once true), "companion
for a StormRaven OS computer you own", "offline workspace with local tools and files".
Never: "replaces your OS", "operating system for your phone", hacking/pentest/exploit/
stealth, antivirus/"protects your phone", unbreakable/military-grade/invented crypto,
financial features, other companies' trademarks, telemetry the build does not show.

## Decisions for Luci

1. One app per platform with Link/Full modes (recommended), or separate listings anyway?
2. Approve a native Kotlin Android build (phase 4), and launcher yes/no (phase 5)?
3. Merge PR #154 only after a green iOS compile (recommended), plus who does the
   `macos-26` workflow PR? Fresh signing + bundle ID are Luci-only.
4. Notifications: local-only v1 (recommended), ntfy doc, or hosted relay?
5. Realm-to-function map above — confirm or correct before code.
6. Price/terms: unconfirmed, Luci's alone; free v1 avoids paid-app agreements.
