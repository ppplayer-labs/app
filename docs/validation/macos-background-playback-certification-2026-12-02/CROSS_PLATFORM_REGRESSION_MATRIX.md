# Cross-Platform Regression Matrix

**Audit Date:** 2026-12-02  
**Strict Evidence Policy:** Compilation and unit tests are never counted as native runtime certification. Platforms without native runtime execution or failing target builds are explicitly marked `PENDING` or `BLOCKED`.

---

## 1. Platform Certification Matrix

| Platform | Static / Unit Status | Build Artifact Status | Native Runtime Certification | Verdict | Notes & Scope |
| :--- | :--- | :--- | :--- | :---: | :--- |
| **macOS** (`arm64` host) | `flutter analyze`: 0 issues; `app` 556 tests + `pp_playback_engine` 101 tests + Swift App Nap checks passed | **PASS** — `PPPlayer.app` Release (`423.1 MB`) | **Verified** — 13 runtime scenarios + 32m & 90m minimized Release soak (`26` auto-transitions, `0` glitches); 4 physical/safety scenarios `BLOCKED` | **CONDITIONAL PASS** | Ready for macOS background playback; physical lock/sleep/BT hot-swap/offline recovery & remaining 30m to 120m soak optional if full protocol sign-off required. |
| **Android** (`API 36.1` emulator) | Covered in shared Flutter test suite + `bindBackgroundPlaybackProviders` (`[startup 1072ms]`) | **PASS** — `app-release.apk` (`93.1 MB`) | **Partial Emulator Verification** — Installed on `Medium_Phone_API_36.1`; cold launch (`PID=3648`), `KEYCODE_HOME` backgrounding, `KEYCODE_POWER` screen lock, `MediaSessionStack` registration (`com.ryanheise.audioservice.MediaButtonReceiver` / `AudioService`), and foreground restore (`PID=3648`, **0 `FATAL EXCEPTION`**). Headless emulator used `-no-audio`, so audible PCM output & Bluetooth controls were **not exercised**. | **CONDITIONAL PASS** | Lifecycle & `AudioService` regression-free on Release APK; physical device audible background + headset button test remains **PENDING**. |
| **Windows** | Shared Dart tests (`556 + 101`) pass; desktop guards reviewed (`setWindowHidden`, `unblockDetachedVideoControllerInit`) | **PENDING** (Windows build host unavailable on macOS) | **BLOCKED / PENDING** (No Windows runtime host available) | **PENDING** | No code changes broke cross-platform compilation of shared code; requires Windows Release build & minimize/hide verification. |
| **Linux** | Shared Dart tests (`556 + 101`) pass; desktop guards reviewed | **PENDING** (Linux build host unavailable on macOS) | **BLOCKED / PENDING** (No Linux runtime host available) | **PENDING** | Shared `media_kit` & `chromium_playback_engine` changes require Linux Release runtime check. |
| **iOS** | Shared `media_handler.dart` & `ios/Runner/AppDelegate.swift` inspected read-only (`AVAudioSession` / CarPlay / PiP handlers preserved) | **BLOCKED** — `flutter build ios --simulator` & `--release --no-codesign` fail on pre-existing `metadata_god` Rust crate `backtrace` compilation errors (`4 previous errors`) under Xcode 27 / iOS 27.0 SDK | **BLOCKED** (Blocked by build failure + no iOS runtime execution) | **BLOCKED** | Pre-existing Rust dependency incompatibility with Xcode 27 SDK; unrelated to background playback changes. Temporary Xcode/lockfile mutations were reverted cleanly. |

---

## 2. Android Release APK Emulator Evidence (`Medium_Phone_API_36.1`)

- **AVD:** `Medium_Phone_API_36.1` (`arm64-v8a`, `-no-window -no-audio -no-boot-anim -no-snapshot-save`, boot completed in `22156 ms`)
- **APK Installed:** `/Users/veneno/Projects/Apps/ppplayer/app/build/app/outputs/flutter-apk/app-release.apk` (`Performing Streamed Install -> Success`)
- **Lifecycle Process Continuity:**
  - `PID_LAUNCH=3648` (`monkey -p com.ppplayer.app`, `Displayed ... +3s717ms`)
  - `KEYCODE_HOME` + `KEYCODE_POWER` -> `PID_BG=3648` (`onActivityStopped old=false new=true inPip=false`)
  - `KEYCODE_WAKEUP` + `wm dismiss-keyguard` + `am start` -> `PID_RESTORE=3648` (`Warning: Activity not started, its current task has been brought to the front`)
- **Startup & MediaSession Logcat:**
  - `[startup 1072ms] AudioHandler init complete`
  - `[startup 1072ms] Background playback providers bind`
  - `[startup 1075ms] MediaSyncService ready`
  - `MediaSessionStack`: `com.ppplayer.app/media-session/2 (ownerPid=3648)` linked to `com.ryanheise.audioservice.MediaButtonReceiver`
  - Crashes: **0 `FATAL EXCEPTION` entries** (the 5 `AndroidRuntime` log lines belonged to `com.android.commands.monkey.Monkey` exiting normally with result code `0`).
- **Cleanup:** Removed `/sdcard/Music/ppplayer_cert_test.wav` and terminated emulator (`EMULATOR_STOPPED`).
