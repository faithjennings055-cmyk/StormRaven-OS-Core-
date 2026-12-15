---
name: Sovereign MDM Hub
description: Centrally managed deployment hub for StormRaven OS fleet profiles and setup scripts.
---

**Infrastructure**:
- Hosted on Zulu's webserver (port 3001).
- Public URL: https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/
- Uses `express.static` for secure delivery of binary assets.

**Delivered Assets**:
- **All-in-One Profile**: Master configuration for all devices.
- **ÁLFHEIMR Web OS**: Specialized profile for the Web OS variant.
- **Full MDM Enrollment**: Enrollment profile for device management.
- **DevBox Setup**: `setup-devbox.sh` and `setup-devbox.sh.sha256` for the gold-standard dev environment.

**Zero Trust Verification**:
- All files are verified with SHA-256 checksums.
- Delivery is handled via static middleware to ensure high availability and zero-error path resolution.

(Created 2026-11-13)
