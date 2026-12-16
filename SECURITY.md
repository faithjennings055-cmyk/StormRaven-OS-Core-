# Security Policy

StormRaven OS is a security-first, zero-trust operating system. We take
vulnerability reports seriously and appreciate responsible disclosure.

## Supported Versions

| Version        | Supported          |
| -------------- | ------------------ |
| `main`         | :white_check_mark: |
| v3.9.x         | :white_check_mark: |
| < v3.9         | :x:                |

Security fixes land on `main` first and are backported to the current
v3.9.x release line when the flaw affects a shipped ISO.

## Reporting a Vulnerability

**Do not open a public issue for a security flaw.**

Report privately through either channel:

1. **GitHub Security Advisories** — use "Report a vulnerability" under
   this repository's Security tab (preferred; keeps the report private
   until a fix ships).
2. **Email** — justinstormraven@gmail.com with subject
   `[StormRaven Security] <short summary>`.

Include: affected version/commit, component (kernel, gateway, installer,
ISO build, UI), reproduction steps, and impact. Do not include live
secrets, private keys, or personal data in a report.

## Response Commitment

- Acknowledgement within **72 hours**.
- Initial severity assessment within **7 days**.
- Fix or mitigation plan communicated before any public disclosure;
  we coordinate disclosure timing with the reporter.
- Credit in the release notes unless you ask to remain anonymous.

## Scope

In scope: StormRaven OS code in this repository — the kernel/gateway,
Pantheon modules, installer and ISO build scripts, and shipped UI.

Out of scope: third-party dependencies (report upstream; tell us too if
StormRaven ships the vulnerable version), social engineering, and
attacks requiring physical access to an unlocked, running machine.

## Hardening Notes for Operators

- The Bifrost gateway binds loopback by default. LAN exposure requires
  `STORMRAVEN_GATEWAY_LAN=1` **and** a set `STORMRAVEN_GATEWAY_TOKEN`;
  every POST requires that token.
- Destructive protocols (Ragnarok/deadman) ship in standby and require
  explicit arming plus a confirmation token. Never arm them by default.
- Hardware keys and signing material must never be committed to this
  repository or baked into an ISO image.
