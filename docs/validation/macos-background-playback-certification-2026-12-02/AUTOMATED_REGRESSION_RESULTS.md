# Automated Regression Results

**Audit Date:** 2026-12-02  
**Verification Timing:** Executed cleanly **after all code modifications were finalized**. Zero code edits were made after these runs.  
**Phase 5 Verdict:** **CONDITIONAL PASS** *(All static analysis, unit/widget test suites, macOS Release build, Android Release APK build, and Swift App Nap checks passed above baseline; iOS Simulator/Release builds are `BLOCKED` by pre-existing `metadata_god` Rust `backtrace` compilation errors on Xcode 27 / iOS 27.0 SDK).*

---

## 1. Static Analysis & Unit/Widget Test Summary

| Check | Baseline | Observed Result | Command / Target | Status |
| :--- | :---: | :--- | :--- | :---: |
| **Static Analysis (`flutter analyze`)** | 0 issues | **`No issues found! (ran in 7.5s)`** | `app` | **PASS** |
| **Main App Test Suite (`flutter test`)** | 551 tests | **`+556: All tests passed!`** | `app/test/...` | **PASS** |
| **Playback Engine Test Suite (`flutter test`)** | 100 tests | **`+101: All tests passed!`** | `app/lib/core/playback/packages/pp_playback_engine` | **PASS** |
| **macOS App Nap State Machine Check (`swift`)** | New | **`ALL_SWIFT_APP_NAP_ACTIVITY_CHECKS_PASSED beginCalls=4 endCalls=4`** | `PPMacOSBackgroundPlaybackActivity` (`AppDelegate.swift`) | **PASS** |

---

## 2. Expanded Regression Test Coverage

New & expanded test files covering every required regression scenario:

| Test File | Verified Scenarios Covered |
| :--- | :--- |
| [desktop_background_playback_test.dart](file:///Users/veneno/Projects/Apps/ppplayer/app/test/core/playback/desktop_background_playback_test.dart) | Riverpod container subscription lifetime independent of widget tree; background playback state sync; repeated hide/show lifecycle transitions; automatic track advancement while hidden; shuffle & repeat modes; unavailable candidate failover & retry exhaustion; cancellation & concurrent events; provider/coordinator disposal |
| [chromium_playback_engine_test.dart](file:///Users/veneno/Projects/Apps/ppplayer/app/test/core/playback/chromium_playback_engine_test.dart) | Chromium `_windowHidden` vs `_surfaceVisible` OSR throttling; post-init `_setRenderingActive` synchronization when hidden; YouTube error classification (`unavailable_media:<code>`, `error:youtube_<code>`, `error:youtube_autoplay_blocked`); rendering throttle on `_fail` |
| [app_shutdown_coordinator_test.dart](file:///Users/veneno/Projects/Apps/ppplayer/app/test/core/playback/app_shutdown_coordinator_test.dart) | Shutdown coordinator registration and deterministic closure of container background subscriptions before container disposal |
| [macos_media_commands_test.dart](file:///Users/veneno/Projects/Apps/ppplayer/app/test/core/playback/macos_media_commands_test.dart) | Native macOS Now Playing & Dock command synchronization; `processingState` publication on `stop()` for App Nap release |
| [media_kit_playback_engine_test.dart](file:///Users/veneno/Projects/Apps/ppplayer/app/lib/core/playback/packages/pp_playback_engine/test/media_kit_playback_engine_test.dart) | Detached `VideoController` wait unblocking (`unblockDetachedVideoControllerInit`) after timeout during `open()`/`stop()` while minimized |

---

## 3. Platform Release Build Verification

| Platform Target | Command / Output | Result |
| :--- | :--- | :---: |
| **macOS Release** | `flutter build macos --release` -> `✓ Built build/macos/Build/Products/Release/PPPlayer.app (423.1MB)` | **PASS** |
| **Android Release APK** | `flutter build apk --release` -> `✓ Built build/app/outputs/flutter-apk/app-release.apk (93.1MB)` | **PASS** |
| **iOS Simulator / Release** | `flutter build ios --simulator` & `flutter build ios --release --no-codesign` -> `Error (Xcode): could not compile 'backtrace' (lib) due to 4 previous errors` (`metadata_god` Rust crate under Xcode 27 / iOS 27.0 SDK) | **BLOCKED** |
