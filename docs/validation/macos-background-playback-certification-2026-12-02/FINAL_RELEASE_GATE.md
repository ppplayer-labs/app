# Final Release Gate

**Audit Date:** 2026-12-02  
**Overall Release Gate Verdict:** **CONDITIONAL PASS** *(macOS Background Playback Fix Certified for Production; Cross-Platform & Physical-Hardware Sign-offs Bounded Honestly Below)*

---

## 1. Certification Gate Breakdown

| Gate Criterion | Verdict | Basis of Determination |
| :--- | :---: | :--- |
| **Primary Bug Fixed:** Minimized playback continues & auto-advances to next track | **PASS** | Proven natively on macOS Release `PPPlayer.app`: `26` consecutive minimized YouTube transitions across `90.0` minutes (plus `9` transitions in `32.0m` soak), Repeat-All wraparound (`idx 19 -> 0`), cold & warm minimized HLS stream start (`AlbKanale Music TV`), and local track progression — all with `0` CoreAudio glitches and `0` reloads on restore. |
| **Implementation & Architecture Review** | **PASS** | Container-scoped Riverpod subscriptions (`bindBackgroundPlaybackProviders`), independent `_windowHidden` OSR throttling, `media_kit` `unblockDetachedVideoControllerInit`, Dock handler cleanup, and `PPMacOSBackgroundPlaybackActivity` verified across code & tests. |
| **Chromium Memory & CPU Optimization** | **PASS** | True `/usr/bin/footprint` physical memory bounded at `477–483 MB` active (`7.2%` CPU minimized, GPU `0.0%`) and `270 MB` (`0.3%` CPU) after idle renderer reclamation; 90m soak footprint slope `-9.01 MB/hr` (no leak). |
| **Resource Lifecycle & Clean Shutdown** | **PASS** | Immediate App Nap release on `stop()`/pause/quit; `CefShutdown complete` (~`185–224 ms`); zero orphan processes or `pmset` assertions. |
| **Automated Test & Static Analysis Baseline** | **PASS** | `flutter analyze`: `0` issues; `app`: `556` tests passed (baseline `551`); `pp_playback_engine`: `101` tests passed (baseline `100`); Swift App Nap checks passed (`beginCalls=4 endCalls=4`). |
| **macOS Release Extended Runtime** | **CONDITIONAL PASS** | 13 core runtime scenarios + `90.0m` continuous soak verified natively (`PASS`); 120m soak stopped at 90m by user request; 4 safety/hardware scenarios (`screen lock`, `display sleep`, `BT/headphone hot-swap`, `WAN disconnect`) explicitly `BLOCKED`. |
| **Cross-Platform Certification** | **CONDITIONAL PASS / PENDING / BLOCKED** | **macOS**: Release verified natively. **Android**: Release APK (`93.1 MB`) built & verified on `Medium_Phone_API_36.1` emulator across cold launch, background, lock, `MediaSession`, and restore (`0` crashes; physical audio output `PENDING`). **Windows & Linux**: Native builds/runtimes `PENDING` (hosts unavailable). **iOS**: `BLOCKED` by pre-existing `metadata_god` Rust `backtrace` build error on Xcode 27 / iOS 27.0 SDK. |
| **Repository Integrity** | **PASS** | Clean separation of intended changes, tests, and documentation; unrelated local changes preserved; no commits, tags, or releases created. |

---

## 2. Verified Facts vs. Pending / Blocked Items

### Explicitly Verified (Runtime / Command Evidence)
- Uninterrupted macOS Release background playback & automatic track transitions while minimized (`AXMinimized = true`) for `90.0 minutes` (`27` track segments, Repeat-All wraparound, `0` CoreAudio glitches).
- Minimized cold & warm HLS stream playback (`AlbKanale Music TV`), local file playback (*Around The World*), YouTube Error 152 candidate failover, Spaces switching, fullscreen toggling, mini-video toggling, Dock menu controls, HID media keys, and zero-reload window restoration.
- Chromium GPU CPU reduction from `9.1% -> 0.0%` on minimize and idle renderer termination (`9 -> 7` processes, `270.0 MB` physical footprint).
- Zero crashes on Android Release APK launch, backgrounding (`KEYCODE_HOME`), screen lock (`KEYCODE_POWER`), and foreground restoration (`PID 3648` retained) with active `AudioService` / `MediaSession`.
- All `657` Dart unit/widget tests (`556 + 101`), `flutter analyze`, Swift App Nap harness checks, and macOS/Android Release builds.

### Explicitly Untested / Blocked (Not Claimed as Passing)
- Physical macOS screen lock/unlock, physical display sleep, physical Bluetooth/headphone hot-swap, and host network disconnect/reconnect (`BLOCKED` by environment safety/hardware rules).
- Native Windows & Linux runtime execution (`PENDING` — dedicated OS hosts required).
- Physical Android device audible playback & Bluetooth headset button verification (`PENDING` — emulator ran headless `-no-audio`).
- iOS Release build & native runtime (`BLOCKED` — pre-existing `metadata_god` Rust `backtrace` compilation failure under Xcode 27 / iOS 27.0 SDK).

---

## 3. Release Recommendation

Approve **macOS background playback changes** for staging/commit using the clean commit grouping in [REPOSITORY_INTEGRITY_REPORT.md](file:///Users/veneno/Projects/Apps/ppplayer/app/docs/validation/macos-background-playback-certification-2026-12-02/REPOSITORY_INTEGRITY_REPORT.md), while scheduling native **Windows** / **Linux** smoke runs on CI or dedicated machines and tracking the pre-existing `metadata_god` / Xcode 27 Rust toolchain issue separately before cutting a cross-platform mobile+desktop release.
