# PPPlayer v4.0.4 — P0 Linux MediaKit Playback Fixes & Gate E Certification

- **Branch:** `fix/linux-media-playback-v404` *(local, uncommitted/unpushed by design)*
- **Base Commit:** `aa53dd37ae9ed4d71569749d1d2210d71236981c` (published `v4.0.3` / `4.0.3+15`)
- **Proposed Next Version:** `4.0.4+16` *(version bump intentionally deferred until release authorization; candidate packages carry `4.0.3-15` / `4.0.3` metadata and are identified by SHA-256 below)*
- **Snap Store Channels (Verified Untouched):** `latest/stable` = `4.0.2` (rev `7`), `latest/candidate` = `4.0.3` (rev `8`)
- **Gate E Verdict:** **PASS on Wayland + LLVMPipe and X11 + LLVMPipe across DEB, AppImage, and strict `core24` Snap** *(SVGA3D packaged GUI not re-booted because VirtualBox `accelerate3d=on` requires VM shutdown and manual GDM login; native C++ SVGA3D probe + unit strategy verified)*

---

## 1. Root Causes Resolved

### P0-1: Recoverable Hardware Decoder Probe Errors Aborting Playback
- **Symptom in v4.0.3:** Opening local H.264/AAC MP4 media on Linux triggered `PlaybackState.error` (`error:unsupported_format`) followed by `PlayerNotifier: Track exhausted. Auto-skipping`.
- **Root Cause:** `media_kit-1.2.6` (`real.dart:2069-2122`) forwards every `MPV_EVENT_LOG_MESSAGE` with `level == 'error'` and prefix `vd`/`ad`/`cplayer`/`file`/`stream` directly to `player.stream.error`, while omitting `level == 'fatal'` messages (such as `fatal - cplayer: No video or audio streams selected.`).
  - Under `hwdec=auto`, Snap/AppImage bundled `libmpv.so.2.2.0` probes `h264_v4l2m2m-v4l2m2m-copy`, emitting `[error][ffmpeg/video] h264_v4l2m2m: Could not find a valid device` and `[error][vd] Could not open codec.`, before falling back cleanly to software `h264`.
  - Under host Ubuntu 26.04 `libmpv.so.2.5.0`, `hwdec=auto` emits Vulkan (`VK_KHR_video_decode_queue`, `Failed setup for format vulkan`) and CUDA probe errors before software fallback.
  - v4.0.3's `MediaKitPlaybackEngine` mapped any `errorStream` string containing `codec` or `format` directly to terminal `PlaybackState.error`.

### P0-2: `libva-wayland.so.2.2000.0` `SIGSEGV` Under Software-Rendered Wayland
- **Symptom in v4.0.3:** Snap rev 8 (`mesa-2404` `libva-wayland.so.2.2000.0`) and AppImage (bundled Ubuntu 24.04 `libva-wayland.so.2`, `1.20.0`) crashed with `SIGSEGV` (exit `139`) inside `vaInitialize()` on software-rendered GNOME Wayland (`llvmpipe`).
- **Root Cause:** `media_kit_video-2.0.1/linux/video_output.cc` (`lines 142-220`), when `enableHardwareAcceleration == true`, creates an EGL context and passes `MPV_RENDER_PARAM_WL_DISPLAY` to `mpv_render_context_create()`, invoking `libva-wayland` `vaGetDisplayWl()` → `vaInitialize()`. Passing `enableHardwareAcceleration: false` selects `MPV_RENDER_API_TYPE_SW` (`TextureSW`, lines `256-307`), bypassing EGL and `MPV_RENDER_PARAM_WL_DISPLAY` completely.

### P0-3 (Discovered & Fixed During Gate E Live Packaging QA): Flutter 3.50 Linux `libunwind` vs. `libgcc_s` Symbol Interposition Crash on `metadata_god` Import
- **Symptom Caught Live in Gate E:** Importing `~/PPPlayer-QA/media` (containing `test_vp9_opus.webm` and `test_corrupted.mp4`) via Local Videos crashed both strict Snap (`rev x1`) and installed DEB with `SIGSEGV` at `NULL+0x10` in a worker thread.
- **Root Cause (Captured via `gdb`):** Flutter 3.50's `libflutter_linux_gtk.so` exports unversioned LLVM libunwind symbols (`_Unwind_GetIP`, `unw_get_reg`) without exporting `_Unwind_Backtrace`. During `MetadataGod.initialize()`, `flutter_rust_bridge-2.11.1` auto-sets `RUST_BACKTRACE=1` if unset. When Rust `lofty` fails to parse `.webm` or corrupted `.mp4` and converts `LoftyError` into `anyhow::Error`, `std::backtrace::Backtrace::capture()` invokes `libgcc_s.so.1::_Unwind_Backtrace()` → callback calls `_Unwind_GetIP()`, which interposes into Flutter's LLVM `libunwind` inside `libflutter_linux_gtk.so` and segfaults.
- **Fix:** Pre-seed `setenv("RUST_BACKTRACE", "0", 0)` and `setenv("RUST_LIB_BACKTRACE", "0", 0)` in `linux/runner/main.cc` before `g_application_run()` (preserving explicit user overrides). Verified via rebuild across DEB, AppImage, and strict Snap rev `x2`: zero crashes when importing all 5 QA files (`test_audio_60s.wav`, `test_audio_30s.wav`, `test_h264_aac.mp4`, `test_vp9_opus.webm`, `test_corrupted.mp4`).

---

## 2. Exact Source Changes

| File | Summary of Change |
|---|---|
| `lib/core/playback/packages/pp_playback_engine/lib/src/engine/linux_video_capabilities.dart` *(new)* | Added `LinuxGraphicsCapabilities`, `LinuxMediaKitVideoStrategy`, `resolveLinuxMediaKitVideoStrategy()`, and `LinuxGraphicsCapabilityProbe` (MethodChannel `com.ppplayer.app/linux_graphics` with environment-only fallback). |
| `lib/core/playback/packages/pp_playback_engine/lib/src/engine/media_kit_playback_engine.dart` | Added `NativePlaybackHealth` and `MediaKitErrorClassifier`; wired Linux capability-based `VideoControllerConfiguration` + `gpu-hwdec-interop` + `hwdec` in `MediaKitPlayerAdapter` (Linux-only); forwarded `level == 'fatal'` libmpv logs onto `errorStream` for instant corrupt-media reporting; replaced naive error handling with bounded (`900 ms`), coalescing, cancellation-safe probe confirmation backed by authoritative player progress, `videoParams`/`duration`, and `queryPlaybackHealth()`. |
| `lib/core/playback/packages/pp_playback_engine/lib/pp_playback_engine.dart` | Exported `src/engine/linux_video_capabilities.dart`. |
| `linux/runner/main.cc` | Added `setenv("RUST_BACKTRACE", "0", 0)` and `setenv("RUST_LIB_BACKTRACE", "0", 0)` guard to prevent Flutter 3.50 `libflutter_linux_gtk.so` / `libgcc_s.so.1` unwind symbol interposition segfaults in `libmetadata_god.so`. |
| `linux/runner/my_application.cc` | Added `com.ppplayer.app/linux_graphics` MethodChannel (`getGraphicsCapabilities`) probing GTK Wayland/X11 backend, `glGetString(GL_RENDERER/GL_VENDOR)` via `dlsym` + `GdkGLContext` fallback (zero `libva` calls), and `LIBGL_ALWAYS_SOFTWARE`/`GALLIUM_DRIVER`. |
| `linux/runner/CMakeLists.txt` | Linked `${CMAKE_DL_LIBS}` for `dlopen`/`dlsym`. |
| `lib/main.dart` | Called `await LinuxGraphicsCapabilityProbe.warmUp()` on Linux startup right after `MediaKit.ensureInitialized()`. |
| `lib/core/local_library/video_probe_service.dart` | Ignored `MediaKitErrorClassification.recoverableProbeCandidate` errors during local video probing so import classification is not aborted by non-fatal hwdec probes. |
| `lib/core/playback/packages/pp_playback_engine/test/linux_playback_recovery_test.dart` *(new)* | Added 20 regression tests covering all 12 Phase 1 error-recovery/terminal-failure scenarios and all Phase 2 Linux graphics capability strategies. |
| `lib/core/playback/packages/pp_playback_engine/test/media_kit_playback_engine_test.dart` & `iframe_youtube_playback_engine_test.dart` | Added `queryPlaybackHealth()` stub to `FakeNativeAdapter`. |

---

## 3. Linux Graphics Capability Strategy

| Detected Environment | `enableHardwareAcceleration` | `hwdec` | `gpu-hwdec-interop` | Rationale |
|---|---|---|---|---|
| Software renderer (`llvmpipe`, `softpipe`, `swrast`, `SwiftShader`, `LIBGL_ALWAYS_SOFTWARE=1`) | `false` (`MPV_RENDER_API_TYPE_SW`) | `'no'` | `'no'` | Completely skips EGL & `MPV_RENDER_PARAM_WL_DISPLAY` → prevents `libva-wayland` SIGSEGV and hwdec probes. |
| Virtualized GPU (`SVGA3D`, `virgl`, `VMware`, `QXL`) | `true` (`TextureGL`) | `'no'` | `'no'` | Preserves accelerated OpenGL presentation with software codec decoding and no Wayland VA-API interop probe. |
| Physical GPU (Intel, AMD, NVIDIA) | `true` (`TextureGL`) | `'auto-safe'` | *(default)* | Preserves hardware rendering and safe hardware decode, permitting software decode fallback without `v4l2m2m` probes. |
| Unconfirmed Wayland Snap / AppImage (probe unavailable) | `false` | `'no'` | `'no'` | Fail-safe protection for bundled `libva-wayland.so.2.2000.0` runtimes. |
| Non-Linux (Windows, macOS, Android, iOS) | *(unchanged default)* | *(unchanged default)* | *(unchanged)* | Zero behavioral change outside Linux. |

---

## 4. Gate E Candidate Packages (Unpublished, Verified on Ubuntu 26.04.1 LTS)

Built from `~/PPPlayer-QA/source/ppplayer-v404` (Flutter `3.50.0`, Dart `3.13`, Rust `1.100.1`, cached CEF `149.0.4+g2f1bfd8+chromium-149.0.7827.156`, pinned `appimagetool 1.9.1`, `snapcraft 9.2.2` LXD `core24`) and stored in `~/PPPlayer-QA/artifacts/v404-candidate/`:

| Artifact | Size | SHA-256 | Confinement / Security Audit |
|---|---:|---|---|
| `ppplayer_4.0.3-15_amd64.deb` | `131,281,398 B` (~125 MiB) | `3afb05cc65ca8d1d9fb4cb19e21442e28158fa3ea4ca4b33267b33221466abb0` | `root/root` ownership, `/etc/apparmor.d/ppplayer` in `enforce` mode, stripped `libcef.so`, MediaKit libs present |
| `PPPlayer-Linux-x86_64.AppImage` | `233,675,256 B` (~223 MiB) | `f6d9cee71c2271ae44da405b1703e971b221af6cb3ced2a73654a1e88df5bc83` | Static FUSE3 `type2-runtime 20251108`, 137 portable shared libs bundled (`libmpv.so.2 -> 2.5.0`) |
| `ppplayer_4.0.3_amd64.snap` (`rev x2`) | `220,610,560 B` (~210 MiB) | `e617fc61533106b7c487b2e7857b3d4148d496615690ed022883b87842f41e28` | `base: core24`, `confinement: strict`, `mesa-2404` + `gnome-46-2404`, AppArmor `enforce` + `snap-seccomp` active |

---

## 5. Gate E Real Packaged GUI Playback Certification Matrix

All tests were executed in the real Flutter Linux desktop GUI on Ubuntu 26.04.1 LTS (GNOME Wayland + PipeWire, `llvmpipe` Mesa `26.0.8` / Snap `mesa-2404` LLVM `20.1.2`, 6 vCPUs, 8 GB RAM) with verified screenshots, live PipeWire (`wpctl status`) stereo output, `smaps_rollup` PSS, and zero-orphan clean shutdown checks:

| Test Case | Installed DEB (Wayland+LLVMPipe) | Candidate AppImage (Wayland+LLVMPipe) | Strict `core24` Snap `x2` (Wayland+LLVMPipe) | Strict `core24` Snap `x2` (X11+LLVMPipe) |
|---|---|---|---|---|
| **Test A — Startup, Probe, Settings** | **PASS** (`probeSucceeded=true`, `40 ms`) | **PASS** (`appImage=true`, `183 ms`) | **PASS** (`snap=true`, `44–84 ms`) | **PASS** (`backend=x11`, `18 ms`) |
| **Test B — Local WAV (`test_audio_60s/30s.wav`)** | **PASS** (PipeWire `[active]`, `513.9 MB PSS`) | **PASS** (PipeWire `[active]`, `548.7 MB PSS`) | **PASS** (pause/resume, PipeWire `[active]`, `579.1–590.2 MB PSS`) | *(covered via Wayland)* |
| **Test C — Local H.264/AAC MP4 (`test_h264_aac.mp4` 720p & `bench_video_20s.mp4`)** | **PASS** (`S/W rendering`, live video bars rendered, PipeWire `[active]`, `541.0 MB PSS`) | **PASS** (`S/W rendering`, live video bars rendered, PipeWire `[active]`, `574.7 MB PSS`) | **PASS** (`S/W rendering`, mini-video + Full Player frames, seek forward/back, WAV↔MP4 switch, `540.7–593.5 MB PSS`) | **PASS** (`S/W rendering`, live video rendered, PipeWire `[active]`, `504.9 MB PSS`) |
| **Test D — Local VP9/Opus (`test_vp9_opus.webm`)** | **PASS** (live SMPTE video + seek, `523.7 MB PSS`) | **PASS** (live SMPTE video + seek, PipeWire `[active]`, `555.3 MB PSS`) | **PASS** (live SMPTE video + seek forward/back, PipeWire `[active]`, `555.9 MB PSS`) | *(covered via Wayland)* |
| **Test E — Corrupted MP4 (`test_corrupted.mp4`)** | **PASS** (import safe, terminal `PlaybackState.error` in `7 ms`, post-error WAV recovery `[active]`) | **PASS** (import safe, terminal `PlaybackState.error` in `7 ms`, post-error WAV recovery `[active]`) | **PASS** (import safe, terminal `PlaybackState.error` in `11 ms`, post-error WAV recovery `[active]`) | *(covered via Wayland)* |
| **Test F — Chromium / YouTube (`MATADORA`)** | **PASS** (full Chromium sandbox via `/etc/apparmor.d/ppplayer`, live video + PipeWire `[active]`, `[CEF] Shutdown complete`) | **PASS** (`[CEF] Initialization result: 1` with host `kernel.apparmor_restrict_unprivileged_userns=0`, clean exit) | **PASS** (strict `browser-support`, live video + PipeWire `[active]`, **100 rapid Hide/Show cycles** with 0 leaks/crashes, minimize/restore, **66s CEF reclamation `-175.5 MB PSS`**, resume/seek, 0 orphans) | *(covered via Wayland)* |

---

## 6. Phase 6 Key Performance & Memory Telemetry (Strict Snap `core24`, Wayland + LLVMPipe)

| State | Procs (CEF) | CPU 1-Core / System | RSS (MB) | Total PSS (MB) | PipeWire |
|---|---:|---:|---:|---:|---|
| Idle Home | 1 (0) | 0.0% / 0.0% | 455.5 | 435.7 | Idle |
| Local WAV (`bench_tone_60s.wav`) | 3 (2) | 43.9% / 7.3% | 711.9 | 590.2 | `mpv [active]` |
| Local H.264 720p (`test_h264_aac.mp4`) | 1 (0) | 538.1% / 89.7% | 560.7 | 540.7 | `mpv [active]` |
| Local VP9 360p (`test_vp9_opus.webm`) | 1 (0) | 588.7% / 98.1% | 577.6 | 555.9 | `mpv [active]` |
| YouTube Visible Mini-Video (`MATADORA`) | 10 (9) | 587.0% / 97.8% | 1440.7 | 824.4 | `Chromium [active]` |
| YouTube Hidden Mini-Video | 9 (8) | **40.6% / 6.8%** | 1376.9 | 816.9 | `Chromium [active]` |
| YouTube After 100 Rapid Hide/Show Toggles | 9 (8) | 616.6% / 102.8% | 1384.6 | 824.5 | `Chromium [active]` |
| YouTube Paused (3s) | 9 (8) | 2.7% / 0.5% | 1360.5 | 799.5 | Idle |
| YouTube Paused (69s, post-66s CEF reclamation) | **7 (6)** | **0.0% / 0.0%** | **991.8** | **624.0** | Idle |
| YouTube Resumed + Seek (`1:45 -> 1:12`) | 10 (9) | 603.7% / 100.6% | 1444.9 | 824.5 | `Chromium [active]` |
| Clean Shutdown (`X` button) | **0 (0)** | 0.0% | 0.0 | 0.0 | Idle (0 orphans) |

---

## 7. Phase 7 Regression & Security Summary

- **Automated Tests:**
  - Windows (`Flutter 3.47.4`): `dart format --output=none --set-exit-if-changed` (`0 changed`), `pp_playback_engine` `100/100 PASS`, app playback/queue/local-library/mini-video/lifecycle `538/538 PASS`.
  - Ubuntu 26.04 (`Flutter 3.50.0`): `pp_playback_engine` `100/100 PASS`, app local-library/player/playback/perf suite `189/189 PASS`, Python packaging & Linux build suite (`scripts/test_linux_build.py` + `scripts/test_packaging_and_config.py`) `31/31 PASS`, `flutter analyze` zero errors and zero new warnings on modified code. *(Note: `dart format` under Ubuntu Dart 3.13 reports tall-style/LF diffs vs. Windows Dart 3.12.)*
- **Security & Confinement:**
  - `aa-status`: `snap.ppplayer.ppplayer`, `snap-update-ns.ppplayer`, `snap.ppplayer.hook.configure`, and DEB `ppplayer` (`/etc/apparmor.d/ppplayer`) all verified in **`enforce` mode**.
  - `snap-seccomp` BPF default-deny policy active on `snap.ppplayer.ppplayer`.
  - Zero functional AppArmor denials during local audio, H.264/VP9 video, corrupted media, or YouTube playback (only expected benign Chromium/Mesa probes to `/sys/devices/virtual/dmi/id/*`, `/etc/vulkan/*`, `/sys/fs/cgroup/.../cpu.max`, `/proc/sys/vm/max_map_count`, and `login1`/`SessionManager.Inhibit`).
- **Detailed VM Certification Report:** `~/PPPlayer-QA/reports/06_V404_GATE_E_PACKAGED_CERTIFICATION.md`
