# PPPlayer 4.0.6 — Published Release Notes

Published release: **4.0.6+18** (December 3, 2026); Windows MSIX **4.0.6.0**; Snap Store **latest/stable rev 12** (`core24`, `strict`, `amd64`); ads-free build.
GitHub Release: <https://github.com/ppplayer-labs/app/releases/tag/v4.0.6>

## Highlights (4.0.4–4.0.6)

- **Windows Chromium Profile Error Fix (`flutter_chromium_webview ^0.5.10`):** Caches and reuses named persistent `CefRequestContext` instances (`profile_ppplayer_youtube_session`) for the lifetime of the CEF runtime and makes autoplay preference writes idempotent, eliminating Windows `"Profile error occurred — Your preferences can not be read"` modal dialogs during rapid track switches and 60-second idle reclamation.
- **Windows Single-Instance Guard:** Adds a Win32 named mutex (`Local\PPPlayer_SingleInstance_Mutex`) in `windows/runner/main.cpp` after CEF subprocess dispatch so relaunching focuses the existing PPPlayer window instead of colliding on shared profile storage.
- **Desktop Background & Minimized Playback Continuity (4.0.5):** Root-bound Riverpod playback, media-sync, and macOS Dock subscriptions keep playback and automatic next-track advancement active when minimized, hidden (`Cmd+H`), or moved across macOS Spaces; detached MediaKit desktop streams start cleanly while minimized; macOS App Nap scopes strictly to active playback.
- **Linux MediaKit, Graphics Fallback & Wayland Throttling (4.0.4):** Prevents recoverable hardware decoder probe errors from aborting local playback, selects software rendering automatically on `llvmpipe`/`SwiftShader`/`SVGA3D` without invoking `libva`, supports GNOME Wayland full-occlusion 1 FPS Chromium throttling, and ships a low-overhead `~11 Hz` equalizer.
- **Ads-Free Build & Verified Distribution:** Ships completely ads-free across macOS (Apple Silicon `arm64`, Developer ID signed & Apple notarized DMG/ZIP), Linux (`.deb` with `/etc/apparmor.d/ppplayer`, FUSE3 AppImage, portable `.tar.gz` with bundled `libmpv.so.2`, and Snap Store `latest/stable` rev `12`), Android (signed APK/AAB), and Windows (`4.0.6.0` Store MSIX for Microsoft Partner Center).

## Known Limitations

- Background YouTube playback on Android when the screen is turned off remains unsupported in this version (local and direct media playback in the background remains supported).
- iOS (`15.0+`) remains in development and is not yet publicly released.
- Physical Chromecast and DLNA receiver qualification remain pending.

See [CHANGELOG.md](../CHANGELOG.md) for the complete version-by-version history.
