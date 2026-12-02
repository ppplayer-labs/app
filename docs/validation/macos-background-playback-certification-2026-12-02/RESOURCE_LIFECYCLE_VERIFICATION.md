# Resource Lifecycle Verification

**Audit Date:** 2026-12-02  
**Verdict:** **PASS**

---

## 1. Riverpod Provider & Subscription Lifecycle (`lib/main.dart`)

- **Initialization:** `bindBackgroundPlaybackProviders(...)` registers container-level `ProviderSubscription`s on `playerProvider`, `mediaSyncServiceProvider`, and `dockMenuServiceProvider` directly on the root `ProviderContainer`, completely independent of UI `TickerMode` gating.
- **No Leaks / Duplicates:** Unit-tested (`desktop_background_playback_test.dart`, `app_shutdown_coordinator_test.dart`) and runtime-verified during Android cold startup (`[startup 1072ms] Background playback providers bind`) and 90-minute macOS minimized soak (`26` uninterrupted transitions).
- **Teardown:** `AppShutdownCoordinator` retains references to the background `ProviderSubscription` list and explicitly calls `.close()` on each subscription before `container.dispose()`. `DockMenuService.dispose()` clears `_channel.setMethodCallHandler(null)` via `ref.onDispose`.

---

## 2. Chromium Browser & OSR Surface Lifecycle (`lib/core/playback/chromium_playback_engine.dart`)

| Event / State | `_windowHidden` | `_surfaceVisible` | `_wantsPlaying` | `_shouldRenderSurface` | Observed Effect |
| :--- | :---: | :---: | :---: | :---: | :--- |
| Visible active playback | `false` | `true` | `true` | `true` | Full rendering (`gpu_process` `9.1%`, Flutter `9.5%`) |
| Window minimized / hidden (`Cmd+H`) | `true` | `true` / `false` | `true` | `false` | OSR paused (`gpu_process` `0.0%`), audio continues cleanly |
| Mini-video hidden while visible | `false` | `false` | `true` | `false` | GPU CPU drops `7.9% -> 0.0%` |
| New track created while minimized | `true` | `true` | `true` | `false` | Once `_playerReady` completes, `_setRenderingActive(createdPlayer, false, force: true)` syncs OSR before `loadVideoById` |
| Failure (`_fail`) | any | any | set inactive | `false` | Rendering throttled immediately on playback error |
| Window restored (`AXMinimized = false`) | `false` | `true` | `true` | `true` | `_shouldRenderSurface` re-enables rendering + `ResizeBrowser 160x90`, **0 browser reloads** |
| Paused >= 60s (`state4_paused_reclaimed`) | `false` | `true` | `false` | `false` | Both renderer processes (`138 MB` footprint) terminated cleanly (`7` processes left at `0.3%` CPU, `270 MB` footprint); resumes in ~`80ms` |

---

## 3. `media_kit_video` Detached Controller Initialization (`pp_playback_engine`)

- **Minimized Cold Start Fix:** When opening HLS/local video tracks (`needsVideoSurface: true`) while macOS window is miniaturized, `VideoController` sets `isVideoControllerAttached = true` synchronously while awaiting `WidgetsBinding.instance.addPostFrameCallback` (which never ticks when minimized).
- `MediaKitPlayerAdapter.unblockDetachedVideoControllerInit(...)` unblocks the detached wait after a `250ms` timeout inside `open()` and `stop()`, and calls `ensureVisualUpdate()` on shared controller creation.
- **Verified in live Release:** Cold launch minimized Dock `Play` on HLS stream *AlbKanale Music TV* progressed `pos_tail_s: [34.33, 36.37, 38.42, 40.48, 42.53]` and attached video cleanly when unminimized.

---

## 4. macOS App Nap & Power Assertions (`macos/Runner/AppDelegate.swift`, `lib/core/playback/media_handler.dart`)

- **`PPMacOSBackgroundPlaybackActivity` State Machine** (verified via Swift unit script `ALL_SWIFT_APP_NAP_ACTIVITY_CHECKS_PASSED beginCalls=4 endCalls=4` and live `pmset -g assertions`):
  - **Acquired (`.userInitiatedAllowingIdleSystemSleep`)**: Only when `processingState` is `playing`, `loading`, or `buffering`.
  - **Transition Grace**: Holds activity for `15.0s` when `processingState == "completed"` so gapless track advancement cannot drop into App Nap between tracks.
  - **Released Immediately**: On `paused`, `idle`, `error`, `stop()` (`_publishIosNowPlaying()` updated to emit `processingState` on `stop()`), or `applicationWillTerminate`.
- **Clean Process Shutdown:** Live Release shutdown emitted `[CEFHost] CefShutdown complete`, leaving **0 orphan processes** and **0 lingering `pmset` assertions**.
