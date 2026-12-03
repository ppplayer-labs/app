# Changelog

All notable changes to PPPlayer will be documented in this file.

## [4.0.6] - 2026-12-03

Release metadata: **4.0.6+18**, Windows MSIX **4.0.6.0**, Snap Store **latest/stable rev 12** (`core24`, `strict`, `amd64`, ads-free build).
Publisher: Devflier.

### Fixed & Improved

- **Windows Chromium Profile Error Fix (`flutter_chromium_webview 0.5.10`):** Upgraded to hosted `flutter_chromium_webview ^0.5.10` (CEF 149), which caches and reuses named persistent `CefRequestContext` instances (`profile_ppplayer_youtube_session`) for the lifetime of the CEF runtime and makes `AllowAutoplay` idempotent. Eliminates the Windows `"Profile error occurred — Your preferences can not be read"` modal dialog caused by `ERROR_SHARING_VIOLATION` races during rapid track switches and 60-second idle browser reclamation.
- **Windows Single-Instance Guard:** Added a Win32 named mutex (`Local\PPPlayer_SingleInstance_Mutex`) in `windows/runner/main.cpp` after CEF subprocess dispatch so launching PPPlayer a second time focuses the existing window instead of colliding on the shared Hive/SQLite/CEF profile directory.

## [4.0.5] - 2026-12-02

Release metadata: **4.0.5+17**, Windows MSIX **4.0.5.0** (ads-free build).
Publisher: Devflier.

### Fixed & Improved

- **Desktop Background & Minimized Playback Continuity:** Bound root Riverpod playback, media-sync, and macOS Dock menu subscriptions at the container level (`bindBackgroundPlaybackProviders`) so active playback and automatic next-track advancement keep running when windows are minimized, hidden (`Cmd+H`), or moved across macOS Spaces without depending on `TickerMode`; added deterministic subscription and Dock channel teardown in `AppShutdownCoordinator` and `DockMenuService.dispose`.
- **Independent Chromium Off-Screen Rendering Throttling & Failover:** Decoupled window-hidden state (`setWindowHidden`) from mini-video surface visibility (`_shouldRenderSurface`), synchronized OSR throttling immediately after browser initialization so newly created track players do not burst at 60 FPS while hidden, and standardized YouTube error classification (`unavailable_media:<code>`) for reliable background candidate failover.
- **Desktop `media_kit` Background & Minimized Stream Playback:** Disabled automatic pause on backgrounding (`pauseUponEnteringBackgroundMode: false`) and added a 250ms detached-controller unblock (`MediaKitPlayerAdapter.unblockDetachedVideoControllerInit`) so HLS streams and video-capable tracks start cleanly even when launched while minimized and attach video surfaces smoothly on restore.
- **Scoped macOS App Nap Activity Management:** Added `PPMacOSBackgroundPlaybackActivity` in `macos/Runner/AppDelegate.swift` scoping `.userInitiatedAllowingIdleSystemSleep` strictly to active `playing`, `loading`, and `buffering` states with a 15-second `completed` transition grace window, and published `processingState` on `stop()` so App Nap releases immediately when paused, stopped, errored, or terminated.

## [4.0.4] - 2026-11-30

Release metadata: **4.0.4+16**, Windows MSIX **4.0.4.0** (ads-free build).
Publisher: Devflier.

### Fixed & Improved

- **Linux MediaKit Codec-Error Recovery (`MediaKitErrorClassifier` & `NativePlaybackHealth`):** Stopped recoverable hardware decoder probe errors (`h264_v4l2m2m`, Vulkan video decode, CUDA probes) from aborting local playback into `Track exhausted. Auto-skipping`, while forwarding `level == 'fatal'` libmpv logs onto `errorStream` for immediate terminal reporting of genuinely corrupted media.
- **Linux Graphics Capability Detection & Software-Rendering Fallback:** Added a GTK3/OpenGL `com.ppplayer.app/linux_graphics` MethodChannel probing Wayland/X11 and `GL_RENDERER`/`GL_VENDOR` without invoking `libva`, selecting `MPV_RENDER_API_TYPE_SW` (`enableHardwareAcceleration: false, hwdec: no, gpu-hwdec-interop: no`) on software renderers (`llvmpipe`/`softpipe`/`swrast`/`SwiftShader`) to eliminate the `libva-wayland.so.2.2000.0` `SIGSEGV` in strict `core24` Snap and AppImage while keeping `TextureGL` active on SVGA3D and physical GPUs.
- **Linux Flutter/Rust Unwind ABI Hardening:** Pre-loaded `libmetadata_god.so` with `RTLD_NOW | RTLD_LOCAL | RTLD_DEEPBIND` in `linux/runner/main.cc` so `_Unwind_Backtrace` and `_Unwind_GetIP` bind coherently to `libgcc_s.so.1` instead of colliding with Flutter 3.50's exported LLVM libunwind, avoided forcing `RUST_BACKTRACE=1` on Linux in `metadata_god::init_app()`, and skipped non-`lofty` video containers and empty files in `metadata_extractor.dart`.
- **Linux Wayland Window Visibility & Chromium Throttling (`flutter_chromium_webview 0.5.9`):** Added GTK3 `visibility-notify-event` (`GDK_VISIBILITY_FULLY_OBSCURED`) and `map`/`unmap` tracking alongside `GDK_WINDOW_STATE_ICONIFIED` so minimizing, workspace switching, or full occlusion on GNOME Wayland suspends CEF off-screen rendering to 1 FPS without suspending background audio, session cookies, or instant restore.
- **Low-Overhead `AnimatedEqualizer`:** Replaced the 60 FPS multi-`AnimatedBuilder`/`FractionallySizedBox` equalizer with a single `RepaintBoundary`-isolated `CustomPainter` driven at ~11.1 Hz (`90 ms` quantized steps), respecting `TickerMode` and `MediaQuery.disableAnimations`, eliminating ~240% 1-core `llvmpipe` CPU overhead on Local Music.

## [4.0.3] - 2026-11-29

Release metadata: **4.0.3+15**, Windows MSIX **4.0.3.0** (ads-free build).
Publisher: Devflier.

### Fixed & Improved

- **Windows Store Version Progression & Accessibility:** Incremented release version to `4.0.3+15` / Windows MSIX `4.0.3.0` (preserving Microsoft Store identity `LucasVeneno.25880C6F60D2E` and publisher `CN=191B0E6A-B98A-4AB5-B2FC-9EBDA47DA56E` to resolve the live Store `4.0.2.0` version collision) and added `ExcludeFocus` to hidden desktop mini-video surfaces alongside `IgnorePointer` and `ExcludeSemantics` so hidden surfaces never capture keyboard focus.
- **Linux AppImage FUSE3 Portability:** Replaced legacy `AppImageKit` `appimagetool` with pinned, SHA-256-verified `AppImage/appimagetool` (`1.9.1`) and static FUSE3-compatible `AppImage/type2-runtime` (`20251108`) so `PPPlayer-Linux-x86_64.AppImage` executes directly on Ubuntu 24.04+/26.04 without `libfuse2` while preserving `--appimage-extract-and-run`.
- **Linux Portable `libmpv.so.2` Bundling & Licensing:** Added deterministic `libmpv.so.2` and compatible non-core transitive library bundling (with `$ORIGIN` RPATH patching, ABI system-library excludelist, and third-party copyright notices under `share/licenses/bundled/`) for both `PPPlayer-Linux-x86_64.AppImage` and `PPPlayer-Linux-x86_64.tar.gz` so local media playback works on clean Linux systems without system `libmpv2`.
- **Linux Chromium Sandbox Preflight Diagnostics:** Added non-destructive user-namespace preflight diagnostics in AppImage `AppRun` and portable `tar.gz` launchers (plus `README-LINUX.txt`) distinguishing app startup/local playback from Ubuntu AppArmor `userns`-restricted Chromium rendering and recommending `.deb` or Snap without weakening AppArmor or adding unrestricted `--no-sandbox` fallbacks.
- **Debian Packaging Hygiene:** Built `.deb` archives with `dpkg-deb --root-owner-group`, normalized file permissions (`0755` for executables/directories, `0644` for icons, `.desktop`, libraries, and `/etc/apparmor.d/ppplayer`), and enforced automated archive ownership/permission audits.
- **Hosted `flutter_chromium_webview ^0.5.8` & Linux Performance Optimization:** Upgraded to hosted `flutter_chromium_webview 0.5.8` (`platform_interface ^0.1.7`) bringing Linux off-screen CEF rendering suspension (`setRenderingActive(bool)` + automatic GTK `GDK_WINDOW_STATE_ICONIFIED` minimize throttling via `SetWindowlessFrameRate(1)` without `WasHidden(true)`), eliminated idle 60 FPS UI animations on Home/Settings/Library, scoped `playerProvider` rebuilds during playback, and added 60-second idle paused Chromium browser reclamation preserving track, position, and YouTube playlist index for transparent resume/seek.
- **Dedicated Snap Candidate Workflow:** Added a standalone `.github/workflows/snap-candidate.yml` workflow restricted strictly to `latest/candidate` with required run ID, SHA-256, Snap metadata verification, and post-upload revision auditing while keeping stable publication isolated in `.github/workflows/release.yml`.

## [4.0.2] - 2026-11-22

Release metadata: **4.0.2+14**, Windows MSIX **4.0.2.0** (ads-free build).
Publisher: Devflier.

### Compatibility

- **macOS:** macOS 13+ on Apple Silicon (`arm64`) validated; Intel/universal builds are not qualified.
- **Windows:** Windows x64 (`4.0.2.0` MSIX generated for Microsoft Partner Center / Microsoft Store submission, where Microsoft signs the package after certification).
- **Linux:** Linux x86_64 (AppImage, `.deb`, portable `.tar.gz`, and Snap). Flathub distribution is pending separate review.
- **Android:** Android API 24+ (`minSdk 24`, ARM64 and x86_64).

### Added & Improved

- **Hosted `flutter_chromium_webview ^0.5.7` (`platform_interface ^0.1.7`):** Upgraded to the published `0.5.7` release on pub.dev (with the verified historical snapshot retained under `third_party/chromium`).
- **Desktop Idle Memory & Startup Optimization:** Implemented lazy desktop playback restoration so paused/restored sessions do not eagerly initialize Chromium/CEF or MediaKit video textures at startup (`0` Chromium subprocesses at idle; measured reference baselines: ~284 MB on Windows 11 x64 and ~163–172 MB on macOS Apple Silicon arm64).
- **Rendering Throttling & Audio-Only Optimization:** Throttles inactive desktop Chromium off-screen rendering via `setRenderingActive(false/true)` when playback is paused/resumed without suspending audio or JavaScript events, bounds desktop image cache allocations (`80 MB` / `300` entries, allocated lazily for Retina/HiDPI displays without scroll-back eviction thrashing), and defers MediaKit video controller/texture allocation for audio-only playback.
- **Smoother Home Scrolling & Artwork Caching:** Eliminated repeated section shimmers, repeated card entry animations, and broad Home rebuilds during scrolling; added shared decode-width bucketing across `PPImage` and `PlaylistCover`, disabled redundant cached artwork fades (`gaplessPlayback` enabled), preserved Home vertical and horizontal scroll positions across scrolling and top-level navigation (`Home` ↔ `Discover` ↔ `Library` ↔ `Playlist`), improved offline stale-while-revalidate cached-content resilience and retry loading states, and hardened Spotify artwork URL parsing and missing-artwork fallbacks (validated on Apple Silicon macOS in profile mode across 30 vertical scroll cycles at Retina 2× with 100% warm image-cache hit rate, 0 evictions, 0 duplicate downloads, 0 scroll jank, and 0 repeated shimmers).
- **Persistent Chromium Sessions:** Preserves the named `ppplayer_youtube_session` profile (`HttpOnly` cookies, `document.cookie`, and `localStorage`) across full application restarts on Windows, Linux, and macOS.
- **Windows Performance & Metadata:** Adopts Chromium 0.5.7's event-driven CEF message pump (`external_message_pump`) and bounded pooled SIMD texture path; customized CEF bootstrap launcher version resources and icons so PPPlayer displays correctly as "PPPlayer" across Windows Task Manager, Explorer file properties, and process lists instead of "CEF Bootstrap Application".
- **Linux Lifecycle, Packaging & Release Channels:** Adopts Chromium 0.5.7's multi-threaded message loop (`MTML`) shutdown hardening, ships a narrowly scoped `.deb` AppArmor `userns` profile (`/etc/apparmor.d/ppplayer`) preserving Chromium's native sandbox on Ubuntu 24.04+/26.04, bundles desktop/AppStream/icon metadata in portable `.tar.gz` archives, scopes Flatpak manifest SHA-256 updates without mutating unrelated manifests, fails non-zero when requested Flatpak builds lack required tooling, suppresses duplicate MPRIS sessions via `CEF_SYSTEM_MEDIA_CONTROLS=0`, and isolates independent publication channels (`GitHub Release` and `Snap Store`) behind explicit manual approval gates.
- **macOS Lifecycle & Persistence:** Forwards `cachePath` into `ChromiumWebViewHost` for cross-restart session persistence, bounds Metal texture/IOSurface caches, retries host socket `listen()` races, removes legacy WebKit timer scanning, and preserves `CEF_SYSTEM_MEDIA_CONTROLS=0`.
- **Android Hardening & Compatibility:** Aligns `minSdk` to 24 matching `flutter_chromium_webview 0.5.7`, adopts `onRenderProcessGone` → `browserCrash` event handling with duplicate-registration fixes, hardens R8 keep rules and edge-to-edge insets, and preserves verified Picture-in-Picture (PiP) behavior.

### Changed

- **Advertising Temporarily Removed (Ads-Free Release):** Removed the Google Mobile Ads SDK, UMP consent flow, banner placements, and Android AdMob App ID so v4.0.2 ships completely ads-free while AdMob app verification is pending.

### Fixed

- **Desktop Mini-Video Rapid Hide/Show Black-Screen & Surface Recovery:** Eliminated `160×90` ↔ `2×2` Chromium/CEF resize storms (`ResizeBrowser` / IOSurface reallocation cascades) during rapid Hide/Show toggling by keeping the playback surface at constant `160×90`, parking hidden desktop surfaces off-screen (`(-9999, -9999)`) with zero-duration visibility transitions while preserving mobile `2×2` peek behavior, and excluding hidden surfaces from pointer hit-testing and screen-reader semantics (`IgnorePointer` + `ExcludeSemantics`). Natively verified on Apple Silicon macOS (real CEF + Metal/IOSurface playback and live YouTube frames across 1x/10x/50x/100x rapid toggles, pause/resume, track switch, and mini/full transitions).
- **Settings Persistence & Toggle Concurrency:** Made `SettingsNotifier.toggleVideo()` and `setPlayerView()` update state synchronously, serialize Hive writes, guard in-flight initial loads against clobbering user toggles, flush already-enqueued writes cleanly across disposal, and surface Hive write failures without unhandled async exceptions.
- **Android Activity Detach Crash & SAF Folder Import:** Prevented `ProviderContainer` disposal crashes during Android Activity detach while Chromium playback is active, and restored Android Storage Access Framework (SAF) local folder import and persistent URI access.
- **Clean Desktop Shutdown:** Added `AppShutdownCoordinator` for single-shot ordered playback and Riverpod container disposal before exit, eliminating orphaned Chromium subprocesses on Windows, Linux, and macOS.
- **Desktop Accessibility:** Added route-local `PlayerRouteTransitionBoundary` preventing orphaned `OverlayPortal` / slider semantics traversal children on Windows.
- **Release Automation Safety & CI:** Added cross-platform PR validation CI (`.github/workflows/pr-validation.yml`), automated packaging/release regression guards, and verified `desktop_lazy_restore_test.dart` on macOS.

## [4.0.1] - 2026-10-16

Release metadata: **4.0.1+13**, Windows MSIX **4.0.1.0**.
Publisher: Devflier.

### Fixed

- macOS duplicate media controls: suppressed Chromium's separate system media session via `CEF_SYSTEM_MEDIA_CONTROLS=0` before CEF initializes, ensuring PPPlayer's native Now Playing controls remain the single authoritative media session.
- Fixed CMake lookup from Homebrew and `/Applications/CMake.app` when building the native CEF framework from Xcode's restricted PATH environment.
- Upgraded `flutter_chromium_webview` to hosted release `0.5.5` from pub.dev.

## [4.0.0] - 2026-10-15

Latest published app release: **4.0.0 (October 15, 2026)**.
Release metadata: **4.0.0+12**, Windows MSIX **4.0.0.0**.
Publisher: Devflier.

### Compatibility changes

- macOS minimum rises from 12 to 13; current candidate validation covers Apple Silicon only. Intel/universal support is not qualified.
- Android builds now package ARM64 and x86_64, without 32-bit ARM.
- iOS deployment target remains 15.0; earlier website 14.0 claims were inaccurate.

### Added and improved since 3.0.2

- Chromium YouTube routing on Android/macOS/Windows/Linux with vendored native sources; iOS retains WebKit. Direct/local media stays on MediaKit.
- Queue redesign with desktop panel/mobile sheet, independent fullscreen navigation, resizable desktop width and debounced persistence.
- Network playlists: M3U/PLS/XSPF/ASX parsing, HLS classification, relative URLs, IPTV headers/groups, deduplication, bounded HTTP reads and timeouts; improved stream error handling and browsing.
- Local-library schema 14 retained-data handling, file access/relinking, metadata and video probing improvements.
- Playback ownership, recovery, source-switching and native control regressions; macOS Chromium video resizing correction and import entitlements.
- Linux packaging scripts for AppImage, Debian and portable archives; artifacts require Linux validation.
- Expanded localization, store-listing tooling, native integration probes and release regression checks.

Full implementation evidence, retained capabilities and unresolved acceptance:
[October 15 audit](docs/RELEASE_AUDIT_2026-10-15.md).


### Changed

- Windows MSIX publisher display name is Devflier; application display name remains PPPlayer.

### Fixed

- macOS normal Quit now forwards Flutter-approved termination retries after Chromium shutdown; validated in an actual Release build with no tracked helper survivors.

- Corrected Android autoplay WebView visibility propagation during Activity minimize. Live screen-off playback still stalls; this correction is not yet a verified background-playback fix.
- Linux packaging builds a fresh release bundle and stops on Flutter build failure, preventing missing or stale artifacts in clean CI.
- Corrected two network-output test files that failed the release formatting check.
- Included the Cupertino icon font required by reachable Flutter controls, eliminating the missing-font release-build warning.

### Validation and documentation

- Added a Python Android acceptance runner for macOS/Linux/Windows covering Home, screen-off, system pause/play and repeated local-video/YouTube transitions.
- Corrected the live Android test to disable PiP for the minimize check, use production persistent-player ownership and verify a ten-second explicit pause.
- Release CI now runs the vendored Chromium package tests, checks frozen source hashes and runs packaging regression guards.
- Updated Android setup, playback architecture, candidate dependency/SDK guidance and platform support documentation. Current results and remaining device/distribution gates are in `docs/validation/pre-release-2026-10-14/REPORT.md`.
- Local static analysis and 604 app/engine/Chromium tests passed at the October 14 checkpoint; this does not announce a published release or certify untested platforms.

### Candidate scope carried forward from unpublished entries

The former 3.0.3 and 3.1.0 headings described candidate work, not published
GitHub releases. Their changes are included in the 4.0.0 draft above. The app
has a v3.0.3 tag but no corresponding published release as of October 15.

## [3.0.2] - 2026-10-06

### Added
- Added lofty v0.22.4 metadata library for audio playback package.

### Changed
- Updated iOS app icons, release documentation, and encryption declaration.
- Hardcoded macOS deployment target to 12.0 to resolve CI build failure.

### Fixed
- Resolved undefined variable error in user authentication module.

## [3.0.1] - 2026-10-02

### Fixed

- The iOS native playback surface no longer automatically pauses imported music when the app enters the background or resumes deliberately paused music on foreground return.
- iOS audio-session activation retries failed attempts and reactivates native playback after pause, while leaving WebKit renderer session activation to WebKit to avoid repeated interruptions.

### Validation

- 417 app and playback-engine tests passed with clean analysis, including background lifecycle, audio-session ownership and explicit system-pause regressions.
- Physical-device background acceptance remains pending. This version entry does not announce a published release.

## [3.0.0] - 2026-10-02

### Added

- macOS Play On shortcut to system Sound settings, with live default-output name and selection from Core Audio.
- macOS Chromecast sender with native Bonjour discovery, Default Media Receiver launch, playback controls and local-file HTTP handoff. Physical receiver validation remains pending.
- Compact desktop navigation and playback controls for narrow windows, a labeled Queue button that opens the queue directly, and adaptive home headings. Fixed playlist-card artwork overflowing its available height.
- Play On access to the iOS system AirPlay picker, with receiver name and active-route selection.
- A dedicated Queue button and responsive video controls, with secondary actions grouped in an options menu.
- Apple-aware file acquisition for network outputs, resolving managed locators and security-scoped bookmarks through local_library.

### Fixed

- iOS imported music now uses durable managed copies instead of temporary file-picker paths.
- Security-scoped file access stays active during local playback and accepted HTTP reads; release waits for readers to finish.
- Fake Cast receiver callbacks are asynchronous and validate endpoint, session and item identity without weakening controller guards.
- iPhone Control Center and lock-screen commands reach playback intent through native and WebKit media-session bridges; explicit pause cancels automatic recovery.
- Background pause reporting reflects renderer state until play is acknowledged.
- AirPlay selection no longer incorrectly leaves This device selected while a receiver is active.
- Local songs no longer inherit a previous video's thumbnail; direct image-provider consumers use PPImage.

### Documentation and validation

- Added current playback and network-output guides, protocol availability and resource-lifetime documentation.
- Physical iPhone checks confirmed local music over AirPlay to a MacBook and system pause/play command delivery. Physical Chromecast and DLNA testing remain pending.
- App checks passed with 294 tests and clean Flutter analysis at the October 1 checkpoint. These changes are not a public-release announcement.

## [2.0.1] - 2026-09-21

### Added
- Added support for Dutch, Romanian, Thai, Ukrainian, Urdu, and Vietnamese localizations.
- Added direct top tracks playback on artist cards in the artist and home screens.
- Added direct playlist and album playback to the AlbumCard hover overlay.
- Added Instagram, Facebook, and LinkedIn links to the about dialog.

### Changed
- Redesigned genre and search category cards with dynamic hash-based colors and icons.
- Updated action buttons in the about dialog.
- Routine maintenance and removal of temporary debugging and development scripts from the repository to reduce clutter.

## [2.0.0] - 2026-09-20

### Added
- Complete local video library and playback support with video controls and thumbnail generation.
- Comprehensive subtitle support with customization, delay adjustment, and selection UI.
- Network stream support with M3U playlist parsing and direct URL resolution.
- Added playback speed controls and an autoplay toggle to the queue view.
- Added Turkish and Guarani localizations.
- Added local genres support.
- Updated app icons, favicon, and theme colors.

### Changed
- Overhauled core architecture and playback engine for improved stability, timeout handling, and session protection.

### Fixed
- Fixed UI inconsistencies with tactile buttons and avatar colors.
- Improved database migration reliability.


## [1.3.5] - 2026-09-16

### Fixed
- Fixed responsiveness issues on the Library screen cards ("Liked Songs" and "Local Music") where text would wrap awkwardly on smaller window widths.

## [1.3.4] - 2026-09-16

### Added
- Added automated MSIX packaging for Windows releases, including Microsoft Store publishing support.

### Fixed
- Fixed splash screen flashing white on startup when dark mode is enabled on some platforms.
- Fixed problems with Picture-in-Picture (PiP) mode.

## [1.3.2] - 2026-09-15

### Fixed
- Fixed an issue where adding a song that was already in a playlist would cause a database error.
- Fixed a severe UI freeze and crash on Windows when navigating to the Playlists view, caused by a system cursor conflict with periodic audio playback sync.

## [1.3.1] - 2026-09-14

### Added
- Implemented the Library screen with filtering, sorting, and search capabilities.
- Added MediaSyncService to synchronize playback status with system OS media controls.
- Implemented local Drift database for persisting playlists and playback history.

## [1.3.0] - 2026-09-13

### Added
- Added localizations for Nigerian Pidgin, Filipino, Latvian, Bengali, Croatian, Malay, Persian, and Estonian languages.


## [1.1.2] - 2026-09-12

### Added
- Added Arabic and Chinese (Simplified & Traditional) localizations.

### Fixed
- Fixed an issue on macOS where the YouTube video player would shift off-center when resizing the application window.

## [1.1.1] - 2026-09-12

### Fixed
- Fixed an issue where the seek bar would instantly snap back to the start position when sliding it immediately after launching the app.
- Fixed the seek bar showing a duration of 0:00 when the app is first launched.

## [1.1.0] - 2026-09-11

### Added
- Comprehensive internationalization and localization across the entire app and website.
- Added full support for 11 global languages: Spanish, French, German, Portuguese, Italian, Japanese, Korean, Chinese, Hindi, Russian, and Arabic.
- Added an in-app language picker in the Preferences menu that applies translations instantly without restarting the app.
- Native OS-level language integrations on Android 13+ and iOS to sync the app's language automatically with system-level per-app language settings.
- Replaced all hardcoded text strings in the app and website with responsive localization keys.

## [1.0.6] - 2026-09-11

### Fixed
- Fixed a critical bug causing the app to crash on a blank screen on fresh installations due to a missing environment configuration file.

## [1.0.5] - 2026-09-11

### Fixed
- Fixed an issue on macOS where background playback would pause between songs when the app was minimized due to App Nap.

## [1.0.4] - 2026-09-11

### Added
- Automated release workflow via GitHub Actions for consistent builds and code signing.
- Official signed and notarized macOS releases now available directly on the website.
- Added MIT License to the repository.

### Fixed
- Fixed submodule checkout configuration in CI workflows.

## [1.0.3] - 2026-09-10

### Added
- Hybrid playback engine providing robust background processing and lock-screen playback capabilities.
- Deduplication and generation IDs to prevent overlapping and stale media commands across WebView bridge.

### Fixed
- Fixed an issue where the song queue would sometimes not automatically advance to the next track.
- Fixed a bug where a paused track would unexpectedly resume when handing off from foreground to PiP or background.
- Accurate millisecond precision reporting for current track position and playback duration.
- Eliminated several IDE linter errors and cleaned up redundant files.

## [1.0.2] - 2026-09-09

### Improved
- Context-aware Autoplay prioritizes original artist before falling back to related artists.
- Tiered Recommendation Engine accurately pulls exact artist tracks without mismatched searches.
- Autoplay uses explicit playback context instead of only relying on majority queue items.

## [1.0.1] - 2026-09-09

### Added
- Autoplay recommendations when the playback queue is ending.
- Custom Spotify and YouTube API credentials.
- Discover section with personalized recommendations.
- Additional language support.
- Added dynamic tooltip that follows the mouse cursor on the seekbar.

### Changed
- Improved playback queue persistence.
- Improved macOS media control integration.
- Updated player animations using Material 3 Expressive-inspired motion.

### Fixed
- Fixed duplicate macOS Now Playing controls caused by WebKit.
- Fixed station tracks not being highlighted correctly.
- Fixed playback state restoration after restarting the app.
- Fixed playback pausing/stopping unexpectedly when dragging the seekbar.
- Fixed bottom player bar rendering fully transparent and unreadable on macOS when playing music.

---

## [1.0.0] - 2026-09-XX

### Added
- Initial public release of PPPlayer.
- Spotify-powered music metadata.
- YouTube-powered audio playback.
- Playlists, favorites and listening history.
- macOS, Windows and Linux support.
