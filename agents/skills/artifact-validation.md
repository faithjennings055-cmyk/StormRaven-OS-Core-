# Skill: artifact-validation

Imported from the Zulu export, adapted to GitHub/local hosting.

Every deliverable (ISO, .mobileconfig, .zip, .sh) ships with SHA-256 sidecar; structural validation (plist/XML) plus checksum verification before delivery; download-then-verify-then-run, never pipe-to-shell.
