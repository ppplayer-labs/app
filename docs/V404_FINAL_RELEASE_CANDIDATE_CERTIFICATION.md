# PPPlayer v4.0.4 — Final Release Candidate Certification Report

- **Date:** 2026-11-29
- **Application Repository:** `ppplayer-labs/app` (`C:\Users\User\Projects\ppplayermusic\app-v403`)
- **Application Branch & Base SHA:** `fix/linux-media-playback-v404` branched from `aa53dd37ae9ed4d71569749d1d2210d71236981c` (published `v4.0.3` / `4.0.3+15`)
- **Chromium Plugin Repository & Branch:** `devflier/flutter_chromium_webview` (`C:\Users\User\Projects\flutter_chromium_webview-linux-render`), isolated branch `fix/linux-wayland-visibility-0.5.9` branched from `e14a703` (`0.5.8`)
- **Target Release Version:** `4.0.4+16` (Windows MSIX `4.0.4.0`, Snap `4.0.4`, Linux DEB `4.0.4-16`)
- **Snap Store Channels (Verified Untouched):** `latest/stable` = `4.0.2` (rev `7`), `latest/candidate` = `4.0.3` (rev `8`)
- **Final Release Candidate Verdict:** **CONDITIONAL GO**

---

## 1. Starting Branch, Baseline SHA & Working-Tree Status

- **App checkout (`app-v403`):** Branch `fix/linux-media-playback-v404` at commit `aa53dd37ae9ed4d71569749d1d2210d71236981c` (`Merge pull request #8 from ppplayer-labs/feat/release-v4.0.3`). All changes remain local and uncommitted/unpushed pending release authorization; incidental test-generated `generated_plugin_registrant.*` and `unit_test_assets` changes were restored cleanly.
- **Chromium plugin checkout (`flutter_chromium_webview-linux-render`):** Isolated branch `fix/linux-wayland-visibility-0.5.9` at commit `e14a703` (`chore(release): prepare flutter_chromium_webview 0.5.8`). All changes remain local and uncommitted/unpushed/unpublished.
- **Ubuntu QA workspace (`~/PPPlayer-QA/`):** Previous Gate E artifacts (`~/PPPlayer-QA/artifacts/v404-candidate/`) and reports (`01`–`06`) preserved untouched; new `4.0.4+16` RC artifacts stored in `~/PPPlayer-QA/artifacts/v404-rc1/`.

---

## 2. Exact Modified & Added Files

### `ppplayer-labs/app` (`fix/linux-media-playback-v404`)
| File | Role |
|---|---|
| `lib/core/playback/packages/pp_playback_engine/lib/src/engine/linux_video_capabilities.dart` *(new)* | Linux graphics capability model, strategy resolver, and `com.ppplayer.app/linux_graphics` MethodChannel probe + env fallback. |
| `lib/core/playback/packages/pp_playback_engine/lib/src/engine/media_kit_playback_engine.dart` | `NativePlaybackHealth`, `MediaKitErrorClassifier`, Linux-only capability-driven `VideoControllerConfiguration` / `hwdec` / `gpu-hwdec-interop`, `level == 'fatal'` forwarding, and bounded (`900 ms`) cancellation-safe decoder-probe recovery. |
| `lib/core/playback/packages/pp_playback_engine/lib/pp_playback_engine.dart` | Exports `linux_video_capabilities.dart`. |
| `linux/runner/main.cc` | Pre-loads `libmetadata_god.so` with `RTLD_NOW \| RTLD_LOCAL \| RTLD_DEEPBIND` (coherently binding `_Unwind_Backtrace` and `_Unwind_GetIP` to `libgcc_s.so.1`) plus `setenv("RUST_BACKTRACE", "0", 0)` / `setenv("RUST_LIB_BACKTRACE", "0", 0)`. |
| `linux/runner/my_application.cc` & `linux/runner/CMakeLists.txt` | Implements `com.ppplayer.app/linux_graphics` GTK3/GL renderer probe without calling `libva`; links `${CMAKE_DL_LIBS}`. |
| `lib/core/playback/packages/metadata_god/rust/src/api/api.rs` | Skips `flutter_rust_bridge::setup_default_user_utils()` auto-setting `RUST_BACKTRACE=1` on `target_os = "linux"` while preserving explicit user env overrides. |
| `lib/core/local_library/metadata_extractor.dart` | Adds `isSupportedByMetadataGod()` skipping non-`lofty` video containers (`.webm`, `.mkv`, `.avi`, `.mov`, etc.) and empty/missing files prior to Rust FFI. |
| `lib/core/local_library/video_probe_service.dart` | Ignores `MediaKitErrorClassification.recoverableProbeCandidate` during local video probing. |
| `lib/main.dart` | Warms up `LinuxGraphicsCapabilityProbe.warmUp()` on Linux startup. |
| `lib/shared/widgets/animated_equalizer.dart` | Replaces 60 FPS multi-`AnimatedBuilder`/`FractionallySizedBox` equalizer with a `RepaintBoundary`-isolated `CustomPainter` ticking at `~11.1 Hz` (`90 ms` quantized steps), respecting `TickerMode` and `MediaQuery.disableAnimations`. |
| `pubspec.yaml`, `snap/snapcraft.yaml`, `windows/runner/resources/update_exe_resources.ps1`, `CHANGELOG.md` | Local RC metadata progression to `4.0.4+16` / MSIX `4.0.4.0` / Snap `4.0.4` (preserving Microsoft Store identity `LucasVeneno.25880C6F60D2E`). |
| `lib/core/playback/packages/pp_playback_engine/test/linux_playback_recovery_test.dart` *(new)*, `media_kit_playback_engine_test.dart`, `iframe_youtube_playback_engine_test.dart` | 20 Linux codec-recovery & graphics-strategy unit tests + `queryPlaybackHealth()` stubs. |
| `test/core/local_library/metadata_extractor_edge_cases_test.dart` *(new)* | 6 edge-case metadata extraction, concurrency, and probe cancellation tests. |
| `test/shared/widgets/playback_indicator_test.dart` | Updated & expanded widget tests verifying ~11.1 Hz discrete cadence, zero 60 FPS ticker, `RepaintBoundary`, `TickerMode=false`, `disableAnimations=true`, and zero parent rebuilds. |
| `scripts/test_packaging_and_config.py` | Updated version progression guard to `4.0.4+16` / `4.0.4.0` / `'4.0.4'`. |
| `docs/V404_LINUX_P0_PLAYBACK_FIXES.md` & `docs/V404_FINAL_RELEASE_CANDIDATE_CERTIFICATION.md` | Engineering and final RC certification reports. |

### `devflier/flutter_chromium_webview` (`fix/linux-wayland-visibility-0.5.9`)
| File | Role |
|---|---|
| `packages/flutter_chromium_webview/linux/include/window_visibility_state.h` *(new)* | Unit-testable GTK3 Wayland + X11 window visibility suspension state machine. |
| `packages/flutter_chromium_webview/linux/flutter_chromium_webview_plugin.cc` | Enables `GDK_VISIBILITY_NOTIFY_MASK \| GDK_STRUCTURE_MASK` on the toplevel `GtkWindow` & `GdkWindow`, wires `window-state-event`, `visibility-notify-event`, `map`, `unmap`, `realize`, and expands `getDiagnostics`. |
| `packages/flutter_chromium_webview/linux/test/flutter_chromium_webview_plugin_test.cc` | Adds 5 native GoogleTest cases covering X11 iconify, Wayland `GDK_VISIBILITY_FULLY_OBSCURED`, focused-window stale-obscure guard, unmap/withdrawn, Hide/Show orthogonality, and exit while suspended. |
| `packages/flutter_chromium_webview/pubspec.yaml` | Local candidate plugin version bumped to `0.5.9` (unpublished). |

---

## 3. Phase 2 — Rust / Flutter Unwind Investigation & Final Mitigation

### ELF & Symbol Resolution Analysis
- `nm -D /opt/ppplayer/lib/libflutter_linux_gtk.so` (Flutter 3.50.0) exports unversioned LLVM libunwind symbols (`_Unwind_GetIP`, `unw_get_reg`, `_Unwind_RaiseException`, `_Unwind_Resume`) without exporting `_Unwind_Backtrace`.
- `libmetadata_god.so` imports `_Unwind_Backtrace@GCC_3.3` and `_Unwind_GetIP@GCC_3.0` (`DT_NEEDED: libgcc_s.so.1, libm.so.6, libc.so.6`).
- Verified via `LD_DEBUG=bindings`:
  - **Without `RTLD_DEEPBIND`:** `_Unwind_Backtrace@GCC_3.3` bound to `libgcc_s.so.1` while `_Unwind_GetIP@GCC_3.0` interposed into `libflutter_linux_gtk.so` → `SIGSEGV` at `NULL+0x10` (`unw_get_reg+41`) whenever `anyhow::Error::from(LoftyError)` captured a backtrace.
  - **With `dlopen(path, RTLD_NOW | RTLD_LOCAL | RTLD_DEEPBIND)`:** `_Unwind_GetIP@GCC_3.0`, `_Unwind_Backtrace@GCC_3.3`, and `_Unwind_GetIPInfo@GCC_4.2.0` **all bind coherently to `/usr/lib/x86_64-linux-gnu/libgcc_s.so.1`**, and subsequent Dart `DynamicLibrary.open('libmetadata_god.so')` reuses the exact handle (`mg1 == mg2`, `same=1`) without touching any symbol binding in `libflutter_linux_gtk.so`.

### Three-Layer Final Mitigation
1. **ABI-level fix (`linux/runner/main.cc`):** Pre-loads `<exe_dir>/lib/libmetadata_god.so` with `RTLD_NOW | RTLD_LOCAL | RTLD_DEEPBIND` plus `setenv("RUST_BACKTRACE", "0", 0)` / `setenv("RUST_LIB_BACKTRACE", "0", 0)` (preserving explicit user overrides).
2. **Rust init hygiene (`metadata_god/rust/src/api/api.rs`):** Skips auto-setting `RUST_BACKTRACE=1` on Linux.
3. **Dart input guard (`metadata_extractor.dart`):** Skips non-`lofty` video containers and empty/missing files before Rust FFI.

### Live Stress Verification (Installed DEB `4.0.4-16` with Explicit `RUST_BACKTRACE=1 RUST_LIB_BACKTRACE=1`)
Imported all 10 edge-case fixtures (`valid.mp3`, `test_audio_30s.wav`, `test_h264_aac.mp4`, `test_vp9_opus.webm`, `test_corrupted.mp4`, `unsupported.xyz`, `empty.mp4`, `truncated.mp4`, `invalid_meta.mp3`, `large_meta.mp3` [2.1 MB ID3 payload]) via both Audio and Video folder imports with `RUST_BACKTRACE=1 RUST_LIB_BACKTRACE=1` explicitly set: **zero `SIGSEGV`**, clean fallback on `truncated.mp4`/`empty.mp4`/`test_corrupted.mp4`, active playback afterward, and clean exit (`~/PPPlayer-QA/logs/v404_rc1_deb_rustbt1.log`).

---

## 4. Phase 3 — Wayland Window Visibility Implementation & Benchmarks

### Empirical GTK3 / GNOME Mutter Findings
Live GTK `3.24.52` / Snap `gnome-46-2404` (`3.24.50`) probes on Ubuntu 26.04 GNOME Wayland established:
- Minimizing never sets `GDK_WINDOW_STATE_ICONIFIED` on Wayland.
- Mutter clears `GDK_WINDOW_STATE_FOCUSED` immediately and delivers `xdg_toplevel::state::suspended` → GTK `visibility-notify-event` (`GDK_VISIBILITY_FULLY_OBSCURED`) after Mutter's 3-second grace timeout (`SUSPENDED_TIMEOUT_MS = 3000`).
- Restoring clears `GDK_VISIBILITY_FULLY_OBSCURED` immediately (`GDK_VISIBILITY_UNOBSCURED`) and restores `GDK_WINDOW_STATE_FOCUSED`.

### State Machine (`WindowVisibilityState`)
Suspends CEF rendering (`SetWindowlessFrameRate(1)` + `OnPaint` suppression preserving last valid texture, `document.visibilityState == 'visible'`, cookies, and PipeWire audio) whenever `!mapped || iconified || withdrawn || (fully_obscured && !focused)`, while keeping unfocused side-by-side visible windows active and guarding focused windows against stale obscure events. Combines orthogonally with Dart's explicit Hide Video (`SetRenderingActive(false)`).

### Measured Before vs. After CPU (Strict `core24` Snap `4.0.4` rev `x3`, Active YouTube `MATADORA`)
| Scenario | Before (`0.5.8` + 60 FPS Eq) | After (`0.5.9` + 11.1 Hz Eq) | Reduction | Audio Continuity |
|---|---:|---:|---:|---|
| **Wayland Visible YouTube** | `587.0%` (97.8% sys) | `310.4%` (51.7% sys) | `-47.1%` | `Chromium [active]` |
| **Wayland Minimized (`Super+H`, steady-state)** | **`724.6%`** (120.8% sys) | **`29.0%`** (4.8% sys; CEF GPU `0%`) | **`-96.0%`** | `Chromium [active]` |
| **Wayland Restored** | `622.9%` | `303.0%` (instant video restore) | — | `Chromium [active]` |
| **Wayland Hide Video** | `40.6%` | **`29.0%`** (4.8% sys) | `-28.6%` | `Chromium [active]` |
| **Wayland Minimized While Hidden** | — | **`25.0%`** (4.2% sys) | — | `Chromium [active]` |
| **Wayland Restored While Hidden** | — | **`21.0%`** (3.5% sys, stays hidden) | — | `Chromium [active]` |
| **X11 Visible YouTube** | — | `275.4%` (45.9% sys) | — | `Chromium [active]` |
| **X11 Minimized (`GDK_WINDOW_STATE_ICONIFIED`)** | — | **`9.0%`** (1.5% sys; main `<1%`, GPU `0%`) | **`-96.7%`** | `Chromium [active]` |
| **X11 Restored** | — | `291.8%` (instant video restore) | — | `Chromium [active]` |
| **Exit While Suspended** | — | Clean exit, **0 orphans** | — | N/A |

---

## 5. Chromium Plugin Changes & Release Dependency Ordering

- `flutter_chromium_webview` branch `fix/linux-wayland-visibility-0.5.9` (`version: 0.5.9`) implements the Wayland visibility fix and native C++ tests (`ALL_WINDOW_VISIBILITY_STATE_TESTS_PASSED`).
- Tracked `app-v403/pubspec.yaml` intentionally keeps `flutter_chromium_webview: ^0.5.8` (no machine-local path override committed). The Ubuntu RC build applied a temporary VM-local `dependency_overrides` pointing to `~/PPPlayer-QA/source/flutter_chromium_webview-0.5.9/flutter_chromium_webview` for runtime verification.
- **Explicit Pre-Release Blocker / Dependency Ordering:** Before tagging/publishing PPPlayer `4.0.4`, publish `flutter_chromium_webview 0.5.9` to pub.dev (with separate user authorization) and update `ppplayer-labs/app/pubspec.yaml` to `flutter_chromium_webview: ^0.5.9` (plus refresh `third_party/chromium` snapshot if required by `verify_chromium_snapshot.py`).

---

## 6. Phase 4 — Software-Rendering CPU Root-Cause Profile

Per-thread `/proc/<pid>/task/*/stat` profiling on strict Snap under Ubuntu VirtualBox `llvmpipe` (6 vCPUs):

| Workload | Total 1-Core CPU | `llvmpipe-*` (Mesa SW GLES) | `io.flutter.rast` | `ppplayer` (UI/GTK) | `libmpv` (`worker`/`core`/`vo`/`ao`) |
|---|---:|---:|---:|---:|---:|
| H.264 720p (`test_h264_aac.mp4`, Home mini-video) | `221.5%` (36.9% sys) | **`202.2%` (91.3%)** | `8.0%` (3.6%) | `6.0%` (2.7%) | **`4.7%` (2.1%)** |
| Local WAV on Local Music (**BEFORE** 60 FPS `AnimatedEqualizer`) | `283.6%` (47.3% sys) | **`258.6%` (91.2%)** | `12.0%` | `9.3%` | `1.4%` |
| Local WAV on Local Music (**AFTER** 11.1 Hz `AnimatedEqualizer`) | **`32.3%` (5.4% sys)** | **`26.7%`** | `1.0%` | `3.3%` | `<1.0%` |

**Conclusion:** `media_kit_video`'s `TextureSW::copy_pixels` already passes a direct pointer (`*buffer = pixel_buffer`, zero extra buffer copy), and `libmpv` H.264 software decoding accounts for only `4.7%` of one core (`2.1%` of total CPU). The remaining `~91%` CPU during active software video playback is **Mesa `llvmpipe` software-rasterizing Flutter Impeller's full `1332×819` OpenGL ES framebuffer on CPU** whenever a frame updates — a VirtualBox software-renderer cost that does not reflect physical GPUs and cannot be reduced further without degrading video frame rate or quality.

---

## 7. Phase 5 — `AnimatedEqualizer` Optimization Results

- Replaced 60 FPS `AnimationController` + 3 `AnimatedBuilder` + 3 `FractionallySizedBox` widgets with a single `RepaintBoundary` + `CustomPaint` driven by `Timer.periodic(Duration(milliseconds: 90))` (`~11.1 Hz`, 9 quantized steps over 810 ms).
- Automatically halts timer on `animating == false`, `TickerMode.of(context) == false`, `MediaQuery.disableAnimationsOf(context) == true`, and `dispose()`.
- **Measured CPU impact on Ubuntu `llvmpipe` (Local Music WAV playing):** **`283.6%` → `32.3%`** 1-core (`47.3%` → `5.4%` system CPU) — an **`88.6%` reduction (`8.8×` lower CPU)** with zero layout shifts and preserved 3-bar visual design.

---

## 8. Phase 6 — SVGA3D Runtime Status

- **Status:** **BLOCKED on manual interactive GDM GUI login** (`/etc/gdm3/custom.conf` has `AutomaticLoginEnable` commented out, so rebooting `Ubuntu 25.04.1` after `VBoxManage modifyvm --accelerate3d on` stops at the GDM password screen and cannot be logged in non-interactively without altering host/OS auth config).
- **Previously verified SVGA3D coverage:** Native C++ `com.ppplayer.app/linux_graphics` GL probe passed live on `SVGA3D; build: RELEASE; LLVM;` (Wayland + X11), and unit tests verify the `SVGA3D` strategy (`enableHardwareAcceleration: true [TextureGL], hwdec: 'no', gpu-hwdec-interop: 'no'`).
- Packaged GUI SVGA3D execution remains an explicit coverage gap documented in the Conditional Go verdict below.

---

## 9. Physical GPU Coverage

- **Not tested** (no physical Intel, AMD, or NVIDIA Linux desktop host attached to this QA session). VirtualBox `llvmpipe`/SVGA3D results are explicitly NOT represented as physical GPU certification.

---

## 10. Cross-Platform Regression Results

| Platform / Suite | Command / Scope | Result |
|---|---|---|
| Windows (`Flutter 3.47.4`) | `pp_playback_engine` (`flutter test`) | **100/100 PASS** |
| Windows (`Flutter 3.47.4`) | App playback/queue/local-library/mini-video/lifecycle (Gate E) | **538/538 PASS** |
| Windows (`Flutter 3.47.4`) | `dart format --language-version=3.8` / `3.7` | **PASS (`0 changed`)** |
| Windows (`Python 3`) | `verify_chromium_snapshot.py` + `unittest discover scripts test_*.py` | **147/147 hashes + 39/39 PASS** (10 Linux-only skipped) |
| Ubuntu 26.04 (`Flutter 3.50.0`) | CI `dart format --language-version=3.8` (app) & `3.7` (engine) | **PASS (`0 changed`, `0 changed`)** |
| Ubuntu 26.04 (`Flutter 3.50.0`) | `pp_playback_engine` (`flutter test`) | **100/100 PASS** |
| Ubuntu 26.04 (`Flutter 3.50.0`) | App `local_library` (incl. 6 new edge tests) + `player` + `playback` + `features/player` + `playback_indicator` | **204/204 PASS** |
| Ubuntu 26.04 (`Python 3`) | `verify_chromium_snapshot.py` + `unittest discover scripts test_*.py` | **147/147 hashes + 39/39 PASS** (1 macOS-only skipped) |
| Ubuntu 26.04 (`Rust 1.100.1`) | `metadata_god` `cargo check --release` | **PASS** |
| Ubuntu 26.04 (`g++ -std=c++20 -Werror`) | `WindowVisibilityState` native C++ unit tests | **PASS** |
| Android / macOS / Windows Release Builds | Not built locally in this Linux RC session (handled by `.github/workflows/release.yml` CI runners) | **NOT EXECUTED LOCALLY** |

---

## 11. Updated Version Metadata (Local Branch Only)

- `pubspec.yaml`: `version: 4.0.4+16`, `msix_version: 4.0.4.0` (preserved `identity_name: LucasVeneno.25880C6F60D2E`, `publisher_display_name: Devflier`, `store: true`).
- `snap/snapcraft.yaml`: `version: '4.0.4'`.
- `windows/runner/resources/update_exe_resources.ps1`: `$fileVersionStr = "4.0.4+16"`.
- `CHANGELOG.md`: Added `## [4.0.4] - Unreleased` section.

---

## 12. Rebuilt `4.0.4+16` RC Package Integrity & SHA-256 Manifest

Stored in `~/PPPlayer-QA/artifacts/v404-rc1/` (`SHA256SUMS.v404-rc1`). Previous Gate E baseline artifacts remain preserved in `~/PPPlayer-QA/artifacts/v404-candidate/`.

| Artifact | Size | SHA-256 | Local Install Status |
|---|---:|---|---|
| `ppplayer_4.0.4-16_amd64.deb` | `126 MiB` | `c0ec8f463f2d197a2b82faff94519a9290d11baee88d3c086fda8767cf465015` | Installed (`ii ppplayer 4.0.4-16`) |
| `PPPlayer-Linux-x86_64.AppImage` | `223 MiB` | `bae9f0683becb0a33b6e1ba47c34bfbe800a94c0627cda1c4fa3f1a2e60fda6e` | Executed & verified (`appImage=true`) |
| `PPPlayer-Linux-x86_64.tar.gz` | `240 MiB` | `2f625877e7cd4abd47b037c82be2bda0fdc068c8ae19159751fb99ba655d9e04` | Archive structure verified (`PPPlayer/...`) |
| `ppplayer_4.0.4_amd64.snap` | `211 MiB` | `4d123775ccbea1ae7071568ff3db7a5d55711d11fb97e8dfe5e09c2db709150e` | Sideloaded strict (`4.0.4 rev x3`) |

---

## 13. Linux GUI Playback Matrix (Combined Gate E + RC1 Verification)

All 5 QA media files (`SHA256SUMS` `5/5 OK`: `test_audio_60s.wav`, `test_audio_30s.wav`, `test_h264_aac.mp4`, `test_vp9_opus.webm`, `test_corrupted.mp4`) plus the 10-fixture edge-case suite were verified:

| Test | DEB `4.0.4-16` | AppImage `4.0.4` | Strict `core24` Snap `4.0.4` (`x3`) |
|---|---|---|---|
| Startup & `com.ppplayer.app/linux_graphics` probe | **PASS** (`40 ms`) | **PASS** (`85 ms`, `appImage=true`) | **PASS** (Wayland & X11) |
| Local WAV (`test_audio_60s/30s.wav`) | **PASS** (`mpv [active]`, `32.3%` CPU w/ eq) | **PASS** (`mpv [active]`) | **PASS** (`mpv [active]`, pause/resume) |
| Local H.264/AAC MP4 (`test_h264_aac.mp4` 720p) | **PASS** (`S/W rendering`, live frames) | **PASS** (`S/W rendering`, live frames) | **PASS** (Wayland & X11, mini + Full Player + seek) |
| Local VP9/Opus (`test_vp9_opus.webm`) | **PASS** (live frames + seek) | **PASS** (live frames + seek) | **PASS** (live frames + seek fwd/back) |
| Corrupted MP4 (`test_corrupted.mp4`) & 10-Fixture `RUST_BACKTRACE=1` Import | **PASS** (`7 ms` error, WAV recovery, 0 crashes) | **PASS** (`7 ms` error, WAV recovery) | **PASS** (`11 ms` error, WAV recovery) |
| YouTube / CEF (`MATADORA`) | **PASS** (full Chromium sandbox via `/etc/apparmor.d/ppplayer`) | **PASS** (`[CEF] Init=1`, host `userns=0`) | **PASS** (Wayland minimize `-96%` CPU, X11 minimize `-96.7%` CPU, 100 Hide/Show cycles, 66s CEF reclamation `-175.5 MB PSS`, 0 orphans) |

---

## 14. CEF Lifecycle & Memory Results

- **Idle Home:** `0` CEF subprocesses, `435.7 MB PSS` (`0.0%` CPU).
- **YouTube Active Mini-Video:** `8–9` CEF subprocesses, `824–851 MB PSS`.
- **100 Rapid Hide/Show Cycles:** `+0.1 MB PSS` delta (`824.4 → 824.5 MB`), zero crashes, zero freezes.
- **Paused 66s Idle Reclamation:** Reclaimed `2` CEF subprocesses and **`175.5 MB PSS` / `368.7 MB RSS`** (`799.5 → 624.0 MB PSS`, `0.0%` CPU), with transparent resume & seek (`1:45 → 1:12`).
- **Clean Shutdown (Active & Suspended):** `[CEF] Shutdown complete`, **0 orphan processes**.

---

## 15. Strict-Confinement Security Results

- **AppArmor (`aa-status`):** `snap.ppplayer.ppplayer`, `snap-update-ns.ppplayer`, `snap.ppplayer.hook.configure`, and DEB `/etc/apparmor.d/ppplayer` (`ppplayer`) all confirmed in **`enforce` mode**.
- **Seccomp:** Snap default-deny BPF allowlist active (`/var/lib/snapd/seccomp/bpf/snap.ppplayer.ppplayer.src`).
- **Chromium Sandbox Boundary:**
  - **DEB:** Uses full native Chromium internal sandbox via `/etc/apparmor.d/ppplayer` (`userns`).
  - **Strict Snap:** Uses outer Snap strict AppArmor + seccomp confinement (`browser-support` + `FLUTTER_CHROMIUM_WEBVIEW_ALLOW_CONTAINER_NO_SANDBOX=1`, explicitly distinct from Chromium's full internal userns sandbox).
  - **AppImage:** Tested on host `kernel.apparmor_restrict_unprivileged_userns = 0`; hosts with `userns=1` retain PPPlayer's non-destructive diagnostic guidance recommending `.deb` or Snap without disabling sandbox security.
- **Snap Store Integrity:** `latest/stable` (`4.0.2`, rev `7`) and `latest/candidate` (`4.0.3`, rev `8`) verified completely unchanged.

---

## 16. Outstanding Risks & Coverage Gaps

1. **`flutter_chromium_webview 0.5.9` Publication Dependency (Release Blocker for Wayland Minimize Fix):** Currently on local branch `fix/linux-wayland-visibility-0.5.9`; must be published to pub.dev and referenced as `^0.5.9` in `app/pubspec.yaml` before official `v4.0.4` CI release builds.
2. **SVGA3D (`accelerate3d=on`) Packaged GUI Verification Gap:** Blocked on manual GDM GUI login after VM reboot (native C++ SVGA3D probe + unit strategy verified; packaged GUI run recommended once logged in).
3. **Physical Linux GPU Coverage Gap:** Intel/AMD/NVIDIA physical Linux hardware smoke test not executed in VirtualBox QA.
4. **Cross-Platform CI Release Builds Pending:** Android, macOS, and Windows release binaries must be built and signed via `.github/workflows/release.yml` on GitHub Actions.
5. **Non-Blocking Shutdown Log Trace:** One benign Riverpod `ProviderContainer was already disposed` stack trace can log during final frame teardown after `[CEF] Shutdown complete` (exit code clean, zero orphans).

---

## 17. Final Release Candidate Decision: **CONDITIONAL GO**

All P0 and P1 Linux playback, crash-hardening (`RTLD_DEEPBIND`), Wayland/X11 window-visibility suspension, `AnimatedEqualizer` CPU optimization, packaging hygiene, automated regression, and strict-confinement security checks **PASSED** on Ubuntu 26.04.1 LTS (`llvmpipe` Wayland & X11).

The verdict is **CONDITIONAL GO** solely due to explicitly bounded external prerequisites:
1. Publishing `flutter_chromium_webview 0.5.9` to pub.dev and updating `pubspec.yaml` from `^0.5.8` to `^0.5.9` (plus updating `third_party/chromium` manifest if required by CI).
2. Executing the CI cross-platform builds (Android, macOS, Windows, Linux) via `.github/workflows/release.yml`.
3. Accepting or closing the SVGA3D (`accelerate3d=on`) / physical GPU Linux smoke-test gap prior to promoting `latest/candidate` → `latest/stable`.

---

## 18. Exact Remaining Actions Before Publication (Awaiting Separate Authorization)

1. Review & commit `fix/linux-wayland-visibility-0.5.9` in `devflier/flutter_chromium_webview`, publish `flutter_chromium_webview 0.5.9` to pub.dev.
2. Update `ppplayer-labs/app/pubspec.yaml` to `flutter_chromium_webview: ^0.5.9` (and sync `third_party/chromium` + `SOURCE_MANIFEST.json` if kept frozen), then commit `fix/linux-media-playback-v404`.
3. Open PR → run `.github/workflows/pr-validation.yml` across Linux, macOS, Windows, and Android.
4. Merge to `main` and dispatch `.github/workflows/release.yml` (build verification first with `publish_github_release: false`, `publish_snap_store: false`).
5. Optionally smoke-test the CI-built Snap on SVGA3D (`accelerate3d=on`) and physical Linux GPU hardware, then promote via explicit manual release approval.
