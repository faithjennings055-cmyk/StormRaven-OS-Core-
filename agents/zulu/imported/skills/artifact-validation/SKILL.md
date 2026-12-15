---
name: artifact-validation
description: Validates technical deliverables (ISO, .mobileconfig, .zip, .sh) using SHA-256 checksums and XML/Plist validation to ensure a 0% error margin.
---

# Sovereign Artifact Validation

This skill ensures that any technical file delivered to the user is bit-perfect and structurally sound.

## Validation Workflow

### 1. Structural Validation (Plists/XML)
For `.mobileconfig`, `.plist`, or any XML-based configuration:
- Use `plistlib` (Python) or `plutil` (macOS/Linux) to verify that the file is a valid property list.
- Check for required keys if the file type is known (e.g., `PayloadType` for `.mobileconfig`).
- Verify that all URLs in the file are reachable (`curl -I`).

### 2. Integrity Validation (Checksums)
Every deliverable must be accompanied by a SHA-256 checksum.
- Generate the hash: `sha256sum <file>`
- Store the hash in a `.sha256` file alongside the artifact.
- When delivering, provide both the link to the file and the explicit SHA-256 string in the message.

### 3. Deployment Validation (One-Liners)
For installation scripts (e.g., `setup-all.sh`):
- Use a "double-check" one-liner that downloads the script AND its checksum, verifies the checksum, then executes.
- Example: `curl -fsSLO <url> && curl -fsSLO <url>.sha256 && sha256sum -c <url>.sha256 && bash <url>`

## Checklist for 0% Error Margin
- [ ] File is a valid XML/Plist (no syntax errors).
- [ ] SHA-256 hash is calculated and provided.
- [ ] All external links are active (200 OK).
- [ ] Installation one-liner includes a checksum verification step.
- [ ] File is shared via `platform web attachments share` or a durable link.
