# Root Cause and Implementation Review

**Audit Date:** 2026-12-02  
**Target Codebase:** `/Users/veneno/Projects/Apps/ppplayer/app` (plus embedded package `pp_playback_engine`)  
**Phase 1 Verdict:** **PASS**

---

## 1. Exact Root Causes Identified

The core defect reported on macOS was two-fold: playback halted or degraded on minimize/hide, and when a track finished while the application window was minimized, the player failed to advance to the next song. Investigation established four distinct interacting causes rather than a single Chromium throttling bug:

1. **Riverpod Subscriptions Suspended When Desktop Window Hidden (`lib/main.dart`):**
   - Root UI trees wrapped inside `TickerMode(enabled: !_isDesktopWindowHidden)` suspended widget-tree `ref.listen` callbacks and frame tickers while the window was hidden/minimized. Because `playerProvider`, `mediaSyncServiceProvider`, and `dockMenuServiceProvider` side-effect listeners were tied to widget visibility/lifecycle, end-of-track transitions and native synchronization stopped firing in the background.
2. **Chromium OSR Rendering Coupled to Desktop Window Hidden State (`lib/shared/widgets/scaffold_with_nav.dart`, `lib/core/playback/chromium_playback_engine.dart`):**
   - `scaffold_with_nav.dart` previously conflated widget surface visibility (`setSurfaceVisible`) with `appWindowHiddenProvider`, while newly created Chromium browsers during track transitions did not deterministically apply the current off-screen rendering (`_shouldRenderSurface`) state once `_playerReady` became true, risking IPC drops, unintended 60 FPS GPU surface rendering while hidden, or missing error classification (`_formatYoutubePlayerError`) during minimized failover.
3. **`media_kit_video` Post-Frame Deadlock on Minimized Window (`lib/core/playback/packages/pp_playback_engine/lib/src/ui/playback_view.dart`, `media_kit_playback_engine.dart`):**
   - `PlaybackView` defaulted `pauseUponEnteringBackgroundMode` to `true`, pausing desktop media on backgrounding.
   - Discovered during live runtime soak testing on HLS network streams: `media_kit_video` `VideoController` sets `isVideoControllerAttached = true` synchronously while deferring native controller creation to `WidgetsBinding.instance.addPostFrameCallback`, which macOS does not tick while miniaturized. Calling `open()` or `stop()` with `needsVideoSurface: true` while minimized blocked indefinitely waiting for a post-frame callback that could never execute until window restore.
4. **Unscoped macOS App Nap & Missing Shutdown/Stop Cleanup (`macos/Runner/AppDelegate.swift`, `lib/core/playback/media_handler.dart`, `lib/core/services/dock_menu_service.dart`):**
   - macOS App Nap needed an explicit process activity scoped to active media states (`playing`, `loading`, `buffering`) with a bounded `completed` transition grace window (`15.0s`), plus immediate release on pause/idle/error/`stop()`/`applicationWillTerminate`.
   - `media_handler.dart` needed `processingState` emitted in `_publishIosNowPlaying()` (shared Darwin channel used by macOS) and published inside `stop()` so App Nap releases immediately when playback stops.
   - `DockMenuService` lacked handler teardown (`setMethodCallHandler(null)`) on provider disposal.

---

## 2. Phase 1 File-by-File Implementation Review

| Component | Symbol(s) Reviewed | Verification Result |
| :--- | :--- | :--- |
| [main.dart](file:///Users/veneno/Projects/Apps/ppplayer/app/lib/main.dart) | `bindBackgroundPlaybackProviders`, `AppShutdownCoordinator`, `_AppLifecycleLoggerState.didChangeAppLifecycleState` | Container-level `container.listen` subscriptions for `playerProvider`, `mediaSyncServiceProvider`, and `dockMenuServiceProvider` remain alive across `TickerMode` gating and are explicitly closed by `AppShutdownCoordinator` before `container.dispose()`. Desktop `AppLifecycleState` routes to `localController.setWindowHidden(hidden)` cleanly. No duplicate listeners or circular dependencies. |
| [chromium_playback_engine.dart](file:///Users/veneno/Projects/Apps/ppplayer/app/lib/core/playback/chromium_playback_engine.dart) | `setWindowHidden`, `_shouldRenderSurface`, `_formatYoutubePlayerError`, `_setRenderingActive`, `_fail` | `_shouldRenderSurface` evaluates `_surfaceVisible && !_windowHidden && _wantsPlaying`. Newly created browsers sync `_setRenderingActive(createdPlayer, _shouldRenderSurface, force: true)` after `_playerReady` initialization prior to `setVolume`/`loadVideoById`. YouTube error codes `{2, 100, 101, 105, 150, 152, 153}` map to `unavailable_media:<code>` for deterministic single-pass candidate failover; other errors map cleanly (`error:youtube_<code>`, `error:youtube_autoplay_blocked`) and throttle rendering on `_fail`. |
| [scaffold_with_nav.dart](file:///Users/veneno/Projects/Apps/ppplayer/app/lib/shared/widgets/scaffold_with_nav.dart) | `setSurfaceVisible(isSurfaceVisible)` | Surface visibility only tracks mini-video / UI surface mounting and is decoupled from desktop `appWindowHiddenProvider`. |
| [playback_view.dart](file:///Users/veneno/Projects/Apps/ppplayer/app/lib/core/playback/packages/pp_playback_engine/lib/src/ui/playback_view.dart) | `pauseUponEnteringBackgroundMode: false` | Prevents `media_kit` from automatically pausing playback when desktop app enters background/hidden state without mutating Android foreground/MediaSession behavior. |
| [media_kit_playback_engine.dart](file:///Users/veneno/Projects/Apps/ppplayer/app/lib/core/playback/packages/pp_playback_engine/lib/src/engine/media_kit_playback_engine.dart) | `MediaKitPlayerAdapter.unblockDetachedVideoControllerInit`, `ensureVisualUpdate` | Uses a `250ms` timeout fallback when unlocking detached `VideoController` creation during `open()` and `stop()`, resolving the minimized `addPostFrameCallback` deadlock while preserving clean video texture attachment on restore (`ensureVisualUpdate()`). |
| [media_handler.dart](file:///Users/veneno/Projects/Apps/ppplayer/app/lib/core/playback/media_handler.dart) | `_publishIosNowPlaying`, `stop` | Emits `'processingState': state.processingState.name` and invokes `await _publishIosNowPlaying()` in `stop()`, guaranteeing macOS native activity release when stopping playback. |
| [dock_menu_service.dart](file:///Users/veneno/Projects/Apps/ppplayer/app/lib/core/services/dock_menu_service.dart) | `dispose` (`ref.onDispose`) | Clears `_channel.setMethodCallHandler(null)` on container disposal. |
| [AppDelegate.swift](file:///Users/veneno/Projects/Apps/ppplayer/app/macos/Runner/AppDelegate.swift) | `PPMacOSBackgroundPlaybackActivity`, `applicationWillTerminate` | Scopes `ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, ...)` strictly to `playing`, `loading`, and `buffering`, holds a `15s` grace timer on `completed` for track transitions, and ends activity on pause/idle/error/shutdown. Does not disable App Nap globally. |

---

## 3. Architecture & Regression Safeguards Verified

- **No global Chromium throttling disabled**: CEF background playback continues natively via Chromium audio focus / `AudioService` while off-screen frame pumping is gated by `_shouldRenderSurface`.
- **Android / iOS isolation**: Desktop container subscriptions and `setWindowHidden` behavior do not interfere with mobile `AudioService` foreground service lifecycle (verified on Android emulator launch/background/lock cycle; `ios/Runner/AppDelegate.swift` inspected read-only and unaffected).
- **External `flutter_chromium_webview` unmodified**: Required zero invasive changes to the CEF plugin itself.
