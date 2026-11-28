# StormRaven GNOME Integration Layer (v3.9.0 Ymir)

Drop-in customization for a real Ubuntu GNOME desktop, used by the Ubuntu ISO builder.

## What it does

Turns stock GNOME into the StormRaven Ymir desktop: Ethereal Void dark theme (GTK3 + GTK4),
left-fixed translucent dock, StormRaven app-grid entries, Ymir wallpaper, and dconf defaults
for dark mode, 24h clock, Inter + JetBrains Mono fonts.

## Usage in the ISO build (inside the chroot)

```bash
apt-get install -y ubuntu-desktop-minimal   # or ubuntu-desktop for the full stack
tar -xzf stormraven-gnome-v3.9.0.tar.gz -C /tmp
bash /tmp/stormraven-gnome/scripts/apply-stormraven-gnome.sh
```

## RAM / size cost

| Option | Extra ISO size | Idle RAM |
| --- | --- | --- |
| `ubuntu-desktop-minimal` (GNOME Shell + core apps) | ~1.2 GB | ~900 MB |
| `ubuntu-desktop` (full Ubuntu app set) | ~1.5 GB | ~1.1 GB |

`minimal` is the recommended default for the StormRaven Ubuntu edition: real GNOME,
real Yaru, all StormRaven branding, without carrying LibreOffice/Thunderbird twice.

## Notes

- Tiny 32-bit edition intentionally stays console-only (decided 2026-11-24) to keep
  RAM footprint under control on 2 GB machines.
- No Moov/ACH-addon content anywhere in this layer. ACH/Sovereign banking features in the
  core are unrelated and must not be stripped.
