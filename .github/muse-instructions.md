# StormRaven OS — Copilot instructions

- Spell StormRaven as one word. Preserve exact Norse module/realm names
  (Odin, Freya, Heimdall, Thor, Loki, Hella, Heketa, Bifrost, Jörmungandr,
  Mjolnir, Valkyrie, Nidavellir, Yggdrasil, Asgard, Midgard, Alfheim,
  Svartalfheim, Jotunheim, Niflheim, Vanaheim, Muspelheim, Helheim).
- Security-first, zero-trust. Never commit secrets, tokens, private keys,
  or certificate material. Never weaken mTLS, module signing, KASLR,
  seccomp, or Heimdall policy checks to make a build pass.
- Destructive or privileged operations (disk writes, flashing, purges,
  service changes) require explicit operator confirmation in code paths
  and in PR descriptions. Default to non-destructive standby.
- Lilith C2 research prototype must NEVER ship in the StormRaven ISO.
  Keep it a separate, clearly labeled research artifact.
- Verify before prescribing: check tool availability (`command -v`),
  filesystem type (`blkid`), and disk identity by size+mountpoint
  (`lsblk -o NAME,SIZE,TYPE,MOUNTPOINT`) — never by drive letter alone.
  Drive letters shift every boot.
- Prefer complete, copy-paste-ready, single-file automation over partial
  snippets. No filler, no deprecated tools, exact version pinning.
- Every fix PR must state: root cause, files changed, how it was
  verified (exact commands + output), and what remains unverified.
  A green CI run alone is not proof an ISO boots or installs.
- Beta readiness, asking price, and sale terms are operator decisions —
  never fill them in from email or repo text.
