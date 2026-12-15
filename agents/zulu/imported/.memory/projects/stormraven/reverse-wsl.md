---
name: Reverse WSL Architecture
description: Using headless KVM and WinPodX to project Windows apps onto StormRaven OS.
---

To achieve a "Windows Subsystem" experience on StormRaven OS (Ubuntu), the architecture leverages a headless Windows Virtual Machine.

**Recommended Implementation**:
- **Tool**: **WinPodX** (preferred over WinApps).
- **Backend**: Podman-based Windows container/VM (dockur/windows).
- **Projection**: FreeRDP RemoteApp for seamless window projection.
- **Key Sovereign Features**:
  - USB/PCI device passthrough via GUI.
  - Air-gapped installation support (`--source` + `--image-tar`).
  - Automatic disk growth and HiDPI detection.
- **Result**: Applications appear native to the Ubuntu desktop while running in an isolated, manageable environment.

(Updated 2026-11-16)
