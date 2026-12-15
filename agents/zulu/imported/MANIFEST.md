# Zulu export import — purge manifest

Source: operator agent export, agent `zulustwin` only (74 files).
Imported sanitized 2026-12-15. Secret values were never read into this repo;
`secrets.env`, setup/agent config, `.npmrc`, MCP config, personal user memory,
photos and brand PDF were excluded. Credential assignments redacted; platform
hosts rewritten to GitHub Pages. Rotate anything that lived in `secrets.env`.

Imported: 57 files. Excluded: 17 files.

- `agents/zulu/imported/skills.json` (19 B, sha256:5875bafd3c61)
- `agents/zulu/imported/schedules.json` (21 B, sha256:130f2e06e8ec)
- `agents/zulu/imported/.gitignore` (44 B, sha256:0a5cbd9f6c7e)
- `agents/zulu/imported/Dockerfile` (529 B, sha256:0a7c73aee2fa)
- `agents/zulu/imported/README.md` (3607 B, sha256:18112da73129)
- `agents/zulu/imported/claude-seat.ts` (648 B, sha256:b8a9b947e2d6)
- `agents/zulu/imported/codex-seat.ts` (2367 B, sha256:6754eb6fc30f)
- `agents/zulu/imported/index.ts` (1661 B, sha256:32c50fe52676)
- `agents/zulu/imported/package.json` (1078 B, sha256:8770db465ef3)
- `agents/zulu/imported/ready.sh` (200 B, sha256:e1a511cc1164)
- `agents/zulu/imported/session.ts` (4888 B, sha256:dd6b188de3ae)
- `agents/zulu/imported/soul.md` (2806 B, sha256:0f5b8260ee95)
- `agents/zulu/imported/start.sh` (780 B, sha256:6dbe39317b92)
- `agents/zulu/imported/tsconfig.json` (504 B, sha256:6487dbded522)
- `agents/zulu/imported/turbo.json` (168 B, sha256:23c88b9eb66e)
- `agents/zulu/imported/validate_profiles.py` (962 B, sha256:70783c565247)
- `agents/zulu/imported/webserver.sh` (1363 B, sha256:084538f37006)
- `agents/zulu/imported/webserver/index.ts` (5539 B, sha256:97f9aaa1521c)
- `agents/zulu/imported/webserver/landing.ts` (9576 B, sha256:7ec250f99c79)
- `agents/zulu/imported/webserver/static/setup-devbox.sh` (3163 B, sha256:ce3cd62cdcbb)
- `agents/zulu/imported/webserver/static/setup-devbox.sh.sha256` (65 B, sha256:bcaea94e04a2)
- `agents/zulu/imported/tools/_example.ts` (838 B, sha256:0ead9c3569db)
- `agents/zulu/imported/skills/.gitkeep` (0 B, sha256:e3b0c44298fc)
- `agents/zulu/imported/skills/stormraven-architecture/SKILL.md` (2014 B, sha256:6e383c9bc26d)
- `agents/zulu/imported/skills/scheduled-workflows/SKILL.md` (9388 B, sha256:29b12e53f6ee)
- `agents/zulu/imported/skills/ios-profile-validator/SKILL.md` (1462 B, sha256:9bf0ae6406e5)
- `agents/zulu/imported/skills/import-config/SKILL.md` (17626 B, sha256:1785172c9931)
- `agents/zulu/imported/skills/image-generation/SKILL.md` (5444 B, sha256:b46621c78600)
- `agents/zulu/imported/skills/artifact-validation/SKILL.md` (1654 B, sha256:6dc7b1ba0f7b)
- `agents/zulu/imported/skills/agent-browser/SKILL.md` (68198 B, sha256:1a7e6dcf4ecb)
- `agents/zulu/imported/scripts/talk.ts` (11947 B, sha256:2f038c60aff9)
- `agents/zulu/imported/scripts/test-chat-completions.ts` (1882 B, sha256:5afb24139c5f)
- `agents/zulu/imported/distro/ci/verify-surface-boot.sh` (1686 B, sha256:355cefcfebca)
- `agents/zulu/imported/.pi/settings.json` (51 B, sha256:ec96f298cad4)
- `agents/zulu/imported/.memory/MEMORY.md` (2428 B, sha256:ad724373d275)
- `agents/zulu/imported/.memory/proactive_logs.md` (1341 B, sha256:6e98bb7b4166)
- `agents/zulu/imported/.memory/reference/express-static.md` (765 B, sha256:9ae49798a3b8)
- `agents/zulu/imported/.memory/projects/stormraven/mdm-hub.md` (864 B, sha256:83db502669f0)
- `agents/zulu/imported/.memory/projects/stormraven/reverse-wsl.md` (802 B, sha256:cb0e67e3a8b5)
- `agents/zulu/imported/.memory/projects/stormraven/v390-32bit-ios.md` (1328 B, sha256:976d1da2adab)
- `agents/zulu/imported/.memory/projects/stormraven/v390.md` (501 B, sha256:b33f78d68016)
- `agents/zulu/imported/.memory/proactive-runs/2026-11-11.md` (878 B, sha256:73b218481285)
- `agents/zulu/imported/.memory/proactive-runs/2026-11-12.md` (987 B, sha256:4a9b778e02ef)
- `agents/zulu/imported/.memory/proactive/2026-11-12.md` (777 B, sha256:f120ae7938c0)
- `agents/zulu/imported/.memory/proactive/2026-11-13.md` (786 B, sha256:f5547210be3a)
- `agents/zulu/imported/.memory/proactive/2026-11-14.md` (487 B, sha256:cba465ac11c7)
- `agents/zulu/imported/.memory/proactive/2026-11-15-audit.md` (741 B, sha256:99e36b0b1674)
- `agents/zulu/imported/.memory/proactive/2026-11-15.md` (619 B, sha256:684cc9476790)
- `agents/zulu/imported/.memory/proactive/2026-11-16-pm.md` (1268 B, sha256:4866bae57b07)
- `agents/zulu/imported/.memory/proactive/2026-11-16-proactive.md` (706 B, sha256:60a87225548d)
- `agents/zulu/imported/.memory/proactive/2026-11-16.md` (875 B, sha256:d6d359a4c20e)
- `agents/zulu/imported/.memory/proactive/2026-11-17.md` (928 B, sha256:28a75c6a96c9)
- `agents/zulu/imported/.memory/proactive/2026-11-18.md` (851 B, sha256:148f81fc2dbe)
- `agents/zulu/imported/.memory/proactive/2026-11-19.md` (1103 B, sha256:724f3682c451)
- `agents/zulu/imported/.memory/proactive/log.md` (1066 B, sha256:02b4a0b3f563)
- `agents/zulu/imported/.githooks/pre-commit` (4414 B, sha256:7be87ef64e51)
- `agents/zulu/imported/EXPORT-README.md` (3065 B, sha256:31cb747fed46)

Excluded (names only):
- `agents/zulustwin/agent.json`
- `agents/zulustwin/setup.json`
- `agents/zulustwin/secrets.env`
- `agents/zulustwin/repo/.npmrc`
- `agents/zulustwin/repo/faith_mockup.png`
- `agents/zulustwin/repo/faith_photo.jpg`
- `agents/zulustwin/repo/image_url.txt`
- `agents/zulustwin/repo/mcp.config.json`
- `agents/zulustwin/repo/mockup.png`
- `agents/zulustwin/repo/package-lock.json`
- `agents/zulustwin/repo/ymir-hud-wide.jpeg`
- `agents/zulustwin/repo/webserver/static/Alfheimr-StarForge-WebOS.mobileconfig`
- `agents/zulustwin/repo/webserver/static/StormRaven-Full-MDM-Enroll.mobileconfig`
- `agents/zulustwin/repo/webserver/static/all.mobileconfig`
- `agents/zulustwin/repo/webserver/static/brand_kit.pdf`
- `agents/zulustwin/repo/.memory/users/01a0990f-986c-77bb-a9fa-30595ba893f0-Faith Jennings/faith.md`
- `agents/zulustwin/documents/madewithlove.jpg`
