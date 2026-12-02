# macOS Runtime Certification

**Audit Date:** 2026-12-02  
**Build Verified:** macOS Release `/Users/veneno/Projects/Apps/ppplayer/app/build/macos/Build/Products/Release/PPPlayer.app` (`423.1 MB`)  
**Host Audio Device:** `MacBook Pro Speakers`  
**Phase 3 Verdict:** **CONDITIONAL PASS** *(13 scenarios PASS on native macOS Release; 4 hardware/system-lock/offline scenarios explicitly BLOCKED by safety or physical-device constraints)*

---

## 1. Scenario Certification Matrix

| Scenario | Verdict | Observed Runtime Evidence |
| :--- | :---: | :--- |
| **Minimize & restore (repeated rapid cycles)** | **PASS** | 5x minimize/restore + 5x `Cmd+H`/show + Finder focus (`dt=13.19s`): `bc=2->2` (no browser reload), `AOC::OnMoreData -15.54 dBFS`, 0 glitches. 90m soak restore (`AXMinimized=false`): `browserCreated=27 -> 27`, `ResizeBrowser 160x90`, playback uninterrupted. |
| **`Cmd + H` hide & app restoration** | **PASS** | Covered inside rapid hide/show/focus cycle above (`bc=2->2`, continuous CoreAudio callback, zero reload). |
| **Switching macOS Spaces** | **PASS** | Switched `Control+Right` to Space 2 for 4s and returned `Control+Left` (`dt=6.55s`): track auto-advanced in Space 2 (`bc=2->3`), `AOC::StartStream => (state=playing)`. |
| **Switching apps & focus loss** | **PASS** | Focus switched repeatedly to Finder (`dt=13.19s`): uninterrupted audio, 0 glitches. |
| **Mini-video visibility changes** | **PASS** | Hide/Show mini-video + minimize while hidden: GPU CPU dropped `7.9% -> 0.0% -> 0.2%`, restored to `7.9%` on reveal (`bc=3->3`, `-18.18 dBFS`, 0 glitches). |
| **Fullscreen transitions** | **PASS** | Toggled `AXFullScreen` true ↔ false (`dt=6.3s`): `bc=3->3`, `AOC::WedgeCheck => (stream is alive)`. |
| **Dock menu playback controls (while minimized)** | **PASS** | Exercised Dock actions while minimized: toggled `Repeat: One -> Repeat: All (repeatMode: 2)`, `Next` under Shuffle (`idx 3 -> 5`), toggled `Shuffle: On -> Off`. |
| **Now Playing & keyboard media controls** | **PASS** | HID `NX_KEYTYPE_NEXT` skipped track (`idx 5 -> 6`, *Going Down*); `NX_KEYTYPE_PLAY` toggled pause/resume cleanly while minimized. |
| **Local audio playback (minimized & restore)** | **PASS** | Track *Around The World* (`sourceType: 'local'`): monotonic position advancement (`28.18s -> 56.61s`) across minimize & restore. |
| **Network stream HLS playback (minimized)** | **PASS** | Verified *AlbKanale Music TV* (`sourceType: 'networkStream'`) both (a) minimized while playing (`15s` active CoreAudio, Hive mtime advancing) and (b) **cold launch minimized via Dock Play** after `unblockDetachedVideoControllerInit` fix (`pos_tail_s: [34.33, 36.37, 38.42, 40.48, 42.53]`, `coreaudiod PreventUserIdleSystemSleep`), with clean video attach on unminimize. |
| **YouTube playback & auto-advance while minimized** | **PASS** | Verified in both 32-minute soak (`soak_metrics_v2.jsonl`: `idx 13 -> 22`, `bc 1 -> 10`) and 90-minute pure-YouTube soak (`soak_2h_metrics.jsonl`: `27` segments / `26` minimized transitions across `idx 0 -> 19 -> 0 -> 6`, `0` audio glitches). |
| **Playlist shuffle, repeat-one, repeat-all** | **PASS** | `Repeat-All` (`repeatMode: 2`) wrapped live during 90m soak (`idx 19 'expectations'` -> `idx 0 'Babydoll'` at 69.0m); Shuffle `Next` (`idx 3 -> 5`) + Dock `Repeat (One)` / `Shuffle (Off)` toggles verified live. |
| **Unavailable video & candidate failover** | **PASS** | Verified unavailable track failover (`7tJ9ZiXnJkM` Error 152 -> `0zNFnT20iUs`) in live Release runtime + multi-candidate dynamic switching during 90m soak. |
| **Application shutdown during active playback** | **PASS** | Clean quit from restored active playback produced `[CEFHost] CefShutdown complete` (~185–224ms teardown), **ZERO orphan `PPPlayer`/`ChromiumWebView` processes**, and **ZERO lingering `pmset` assertions**. |
| **Screen lock & unlock** | **BLOCKED** | Not executed for safety compliance (screen locking prohibited in automated headless session). |
| **Display sleep & recovery** | **BLOCKED** | Not executed for safety compliance (display sleep prohibited; `NoDisplaySleepAssertion "Video Wake Lock"` observed active during active YouTube playback). |
| **Headphone / Bluetooth device hot-swap** | **BLOCKED** | Physical audio route change unavailable (`MacBook Pro Speakers` only connected output). |
| **Temporary network disconnect & recovery** | **BLOCKED** | Not executed for safety compliance (disabling host Wi-Fi/Ethernet prohibited to preserve workspace connectivity). |
