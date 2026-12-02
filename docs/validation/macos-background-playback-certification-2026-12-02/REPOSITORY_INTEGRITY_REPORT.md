# Repository Integrity Report

**Audit Date:** 2026-12-02  
**Workspace Root:** `/Users/veneno/Projects/Apps/ppplayer`  
**Execution Policy:** No commits, pushes, tags, dependency publications, or releases were created. Unrelated local changes and untracked local artifacts were preserved untouched.

---

## 1. Repository & Submodule Inventory

| Path | Git Head / State | Working Tree Status | Classification |
| :--- | :--- | :--- | :--- |
| `/Users/veneno/Projects/Apps/ppplayer` | Parent monorepo | `M .DS_Store`, `M app`, `M website` | `.DS_Store` (macOS metadata, unrelated); `app` (intended dirty submodule changes); `website` (pre-existing local submodule pointer bump `c0285b1 -> 9335101`, preserved untouched) |
| `/Users/veneno/Projects/Apps/ppplayer/app` | `3d84f15214b3573c59d1e3a95db2150f3ad7c2f4` (`v4.0.4-4-g3d84f15`, bumped from `6cea891` prior to session) | 12 modified files (`+592 / -55` before untracked) + 1 untracked test + 10 certification docs under `docs/validation/macos-background-playback-certification-2026-12-02/` | Intended source & test modifications + Phase 7 certification evidence package |
| `/Users/veneno/Projects/Apps/ppplayer/website` | `9335101465846076d7e2da2ed7db07c083dbc79c` (`heads/main`) | Clean working tree inside submodule | Pre-existing user submodule state; preserved untouched |
| `/Users/veneno/Projects/packages/flutter_chromium_webview` | `ae18d78b0e91b80a712f1f1180fce499e1094909` | Clean working tree (no modifications) | Validated clean; no changes needed in external CEF plugin |

---

## 2. Intended Source, Native, and Automated Test Modifications (`app`)

Every tracked/new source modification in `app` directly addresses or verifies background playback, rendering synchronization, shutdown cleanup, or macOS App Nap scoping:

| File | Diff Stat (`+/-`) | Purpose |
| :--- | :--- | :--- |
| `lib/main.dart` | `+58 / -7` | Container-level `bindBackgroundPlaybackProviders(...)` subscriptions independent of `TickerMode`; `setWindowHidden(...)` lifecycle wiring; `AppShutdownCoordinator` subscription cleanup |
| `lib/core/playback/chromium_playback_engine.dart` | `+67 / -17` | Independent `_windowHidden` vs `_surfaceVisible` OSR rendering throttle (`_shouldRenderSurface`), `_playerReady` guard, post-init `_setRenderingActive(..., force: true)` sync, YouTube error classification (`unavailable_media:<code>`, `error:youtube_<code>`, `error:youtube_autoplay_blocked`), rendering throttle on `_fail` |
| `lib/shared/widgets/scaffold_with_nav.dart` | `+1 / -3` | Decoupled `setSurfaceVisible(isSurfaceVisible)` from desktop `appWindowHiddenProvider` |
| `lib/core/playback/packages/pp_playback_engine/lib/src/ui/playback_view.dart` | `+3 / -5` | Set `pauseUponEnteringBackgroundMode: false` on `media_kit` `Video` controller config |
| `lib/core/playback/packages/pp_playback_engine/lib/src/engine/media_kit_playback_engine.dart` | `+48 / -12` | `MediaKitPlayerAdapter.unblockDetachedVideoControllerInit(...)` (250ms timeout) breaking `media_kit_video` minimized `addPostFrameCallback` deadlock + `ensureVisualUpdate()` on shared controller creation |
| `lib/core/playback/media_handler.dart` | `+2 / -0` | Include `processingState` in `_publishIosNowPlaying()` and publish on `stop()` so macOS App Nap releases immediately |
| `lib/core/services/dock_menu_service.dart` | `+5 / -0` | Added `dispose()` clearing `_channel.setMethodCallHandler(null)` wired via `ref.onDispose` |
| `macos/Runner/AppDelegate.swift` | `+75 / -9` | `PPMacOSBackgroundPlaybackActivity` scoping `.userInitiatedAllowingIdleSystemSleep` to `playing | loading | buffering` with 15s `completed` grace and immediate release on pause/idle/error/shutdown |
| `test/core/playback/desktop_background_playback_test.dart` | New (`??`) | Automated regression suite covering container subscription lifetime, auto-advance while hidden, shuffle/repeat, candidate failover, and shutdown disposal |
| `test/core/playback/chromium_playback_engine_test.dart` | `+159 / -0` | Chromium window hiding vs surface visibility, post-creation render sync, and YouTube error classification tests |
| `test/core/playback/app_shutdown_coordinator_test.dart` | `+69 / -1` | Shutdown coordinator cancellation and background subscription closure tests |
| `test/core/playback/macos_media_commands_test.dart` | `+66 / -0` | Native macOS Now Playing / media command / App Nap state publishing tests |
| `lib/core/playback/packages/pp_playback_engine/test/media_kit_playback_engine_test.dart` | `+39 / -1` | Regression test verifying detached `VideoController` wait unblocking (`unblockDetachedVideoControllerInit`) and completion |

*(Transient edits made by Xcode/Flutter tooling during the blocked iOS build attempt — `ios/Runner.xcodeproj/project.pbxproj` and `pubspec.lock` — were explicitly reverted so zero unintended lockfile or Xcode project diffs remain.)*

---

## 3. Unrelated Local Files, Ignored Artifacts, and Finder Metadata

1. **`.DS_Store` files**: Present in the monorepo root (`M .DS_Store` tracked) and as ignored/untracked macOS Finder metadata across `app/`, `app/*/.DS_Store`, `website/*/.DS_Store`, and `verification/.DS_Store`. **Preserved untouched.**
2. **Pre-existing `website` submodule pointer (`c0285b1 -> 9335101`)**: Already present in `ppplayer` root before this audit. **Preserved untouched.**
3. **Database files**:
   - `app/ppplayer_db.sqlite` (`88 KB`, mtime `Oct 13 14:51`): Pre-existing local fixture/database properly ignored by `.gitignore:71` (`ppplayer_db.sqlite`). No accidental new `.db` or `.sqlite` files were created in the repository.
4. **Environment & keystore files (ignored)**: `.env`, `.env.android_release`, `.env.macos_release`, `android/app/keystore.jks`, `android/local.properties`, IDE `.idea/` files remain ignored (`!!`).
5. **Runtime caches & temporary diagnostics**: Written strictly outside the git working tree inside `/Users/veneno/.gemini/antigravity/brain/7ac2315e-ee3d-4022-863c-91b2588b56e5/scratch/` (`soak_2h_metrics.jsonl`, `phase2_memory_profile.json`, screenshots, `ppplayer_cert_test.wav`) and macOS `Application Support/com.ppplayer.app/`.
6. **Build outputs**: Created inside gitignored `app/build/` (`PPPlayer.app`, `app-release.apk`).

---

## 4. Proposed Commit Structure (Not Executed)

Following `AGENTS.md` naming neutrality rules (e.g., neutral release/branch naming such as `release/<version>`):

1. **Commit 1 (`app` submodule) — Core background playback & lifecycle fixes**
   - `lib/main.dart`
   - `lib/shared/widgets/scaffold_with_nav.dart`
   - `lib/core/playback/chromium_playback_engine.dart`
   - `lib/core/playback/media_handler.dart`
   - `lib/core/services/dock_menu_service.dart`
   - `macos/Runner/AppDelegate.swift`
2. **Commit 2 (`app` / `pp_playback_engine`) — `media_kit` background playback & minimized controller unblock**
   - `lib/core/playback/packages/pp_playback_engine/lib/src/ui/playback_view.dart`
   - `lib/core/playback/packages/pp_playback_engine/lib/src/engine/media_kit_playback_engine.dart`
   - `lib/core/playback/packages/pp_playback_engine/test/media_kit_playback_engine_test.dart`
3. **Commit 3 (`app` submodule) — Automated regression test suite**
   - `test/core/playback/desktop_background_playback_test.dart`
   - `test/core/playback/chromium_playback_engine_test.dart`
   - `test/core/playback/app_shutdown_coordinator_test.dart`
   - `test/core/playback/macos_media_commands_test.dart`
4. **Commit 4 (`app` submodule) — Certification evidence reports**
   - `docs/validation/macos-background-playback-certification-2026-12-02/*.md`
5. **Commit 5 (`ppplayer` root monorepo, only when ready to advance pointers)**
   - Stage only `app` (and separately decide on `website` / `.DS_Store` per release hygiene).

---

## 5. Verdict

**PASS** — Working tree state is clean of unintended edits, external `flutter_chromium_webview` is unmodified, temporary diagnostics stayed out of git, and user local changes were preserved intact.
