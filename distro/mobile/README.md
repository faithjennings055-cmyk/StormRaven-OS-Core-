# StormRaven OS Mobile (Ubuntu 24.04 LTS "Noble Numbat")

StormRaven OS runs end-to-end on mobile devices via three complementary layers:

1. **Instant Mobile PWA (GitHub Pages) + Local Bifrost Gateway** (`https://faithjennings055-cmyk.github.io/StormRaven-OS-Core-/`)
   - Open directly in **Safari on iOS** or **Chrome/Edge on Android** — zero configuration required.
   - Connects to the local `StormRaven.Kernel` gateway (`http://127.0.0.1:8787`) (`sr.bridge.mobile.v1`) and the **Odin Python Pantheon** (`odin.py`, `thor.py`, `freya.py`, `heimdall.py`, `bifrost.py`).
   - Install to your phone's home screen (**Share → Add to Home Screen** on iOS, or **Install App** on Android) for a standalone full-screen OS interface.

2. **Ubuntu 24.04 LTS ("Noble Numbat") On-Device Mobile Environment (Android / Linux Mobile / iOS UTM)**
   - Run the full Ubuntu 24.04 LTS rootfs + StormRaven Python Pantheon (`Odin`, `Thor`, `Freya`, `Heimdall`, `Bifrost`, `Luci`, `Solomon`, `Heketa`, `Lynn`) directly on your phone using **Termux (`proot-distro`)** on Android or any Linux mobile environment (Ubuntu Touch, PostmarketOS, Droidian, Mobian, iSH/UTM on iOS):
   ```bash
   curl -fsSLO https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/distro/scripts/install-mobile.sh && curl -fsSLO https://raw.githubusercontent.com/faithjennings055-cmyk/StormRaven-OS-Core-/main/distro/scripts/install-mobile.sh.sha256 && sha256sum -c install-mobile.sh.sha256 && bash install-mobile.sh
   ```
   - Once installed, run:
     ```bash
     stormraven status
     stormraven odin
     stormraven odin check_ip
     stormraven odin heimdall_scan
     ```

3. **Native Mobile Apps (`StormRaven.Mobile` .NET 8 MAUI & `ios/StormRavenCompanion` SwiftUI)**
   - **`StormRaven.Mobile/`**: Cross-platform `.NET 8 MAUI` app targeting both `net8.0-ios` and `net8.0-android`. Embeds `StormRaven.Kernel.Portable` (`ContextBus`, `EdgeTabsProvider`, `DecisionEngine`, `StormRavenDb`) inside `KernelHostedService` for on-device kernel execution and remote Bifrost gateway syncing.
   - **`ios/StormRavenCompanion/`**: Native SwiftUI iOS 17+ companion app supporting the LAN/local Bifrost gateway (`http://<host>:8787`).
