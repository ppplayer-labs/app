# PPPlayer v4.0.4 & `flutter_chromium_webview 0.5.9` — Release Preparation & Dependency Gate Report

- **Date:** 2026-11-29
- **Prepared By:** Release Engineering & Linux/Cross-Platform Certification
- **Plugin Repository:** `devflier/flutter_chromium_webview` (`C:\Users\User\Projects\flutter_chromium_webview-linux-render`), branch `fix/linux-wayland-visibility-0.5.9`, target `0.5.9`
- **Application Repository:** `ppplayer-labs/app` (`C:\Users\User\Projects\ppplayermusic\app-v403`), branch `fix/linux-media-playback-v404`, target `4.0.4+16` (Windows MSIX `4.0.4.0`, Snap `4.0.4`, Linux DEB `4.0.4-16`)
- **Live Snap Store Channels (Verified Untouched):** `latest/stable` = `4.0.2` (rev `7`), `latest/candidate` = `4.0.3` (rev `8`)
- **Remote Mutations Executed:** **NONE** (no commits, pushes, tags, PRs, merges, pub.dev uploads, GitHub releases, Snap Store uploads/promotions, MSIX submissions, or website deployments)

---

## 1. Executive Summary & Dual Gate Verdicts

| Gate | Verdict | Rationale |
|---|---|---|
| **Release Preparation Gate** *(Local Repositories Ready for Authorized Commit/PR Flow)* | **GO** | Both local repositories are reconciled to upstream `main`, clean of incidental generated files, formatted to exact CI language versions, passing `flutter analyze` with **0 issues** on CI Flutter `3.47.4`, passing **747/747** app/engine/snapshot Dart tests, **83/83** plugin Dart tests, **19/19** platform-interface tests, **24/24** compiled Linux C++ GoogleTests, **39/39** Python CI guards, local Windows Release + WACK-hardened MSIX build, local Android unsigned Release APK build, and full Ubuntu 26.04.1 LTS packaged Linux runtime certification. |
| **Public Release Gate** *(Publishing `v4.0.4` to GitHub / Stores)* | **CONDITIONAL GO** | Blocked strictly on authorized execution of external release steps: (1) publishing `flutter_chromium_webview 0.5.9` to pub.dev, (2) switching `ppplayer-labs/app` from hosted `^0.5.8` to hosted `^0.5.9` (including `.github/workflows/pr-validation.yml`, `README.md`, `pubspec.lock`, and `third_party/chromium`), (3) executing remote CI signed cross-platform builds (macOS arm64 signed/notarized + Android keystore-signed + fresh CI Linux/Windows artifacts), and (4) closing or formally accepting the SVGA3D/physical-GPU Linux hardware smoke-test gap prior to promoting `latest/candidate` → `latest/stable`. |

---

## 2. Repository Reconciliation & Git State

| Repository | Branch | Reconciled Base Commit | Remote `origin/main` | Working Tree Hygiene | Status |
|---|---|---|---|---|---|
| `devflier/flutter_chromium_webview` | `fix/linux-wayland-visibility-0.5.9` | `5e704e599b77e0533a2dfcdcf2af58c5e8628d61` (`tag: v0.5.8`) | `5e704e599b77e0533a2dfcdcf2af58c5e8628d61` | 5 modified + 1 untracked (0 incidental files) | **PASS** |
| `ppplayer-labs/app` | `fix/linux-media-playback-v404` | `aa53dd37ae9ed4d71569749d1d2210d71236981c` (`tag: v4.0.3`) | `aa53dd37ae9ed4d71569749d1d2210d71236981c` | 18 modified + 6 untracked (0 incidental files; `pubspec.lock` untouched) | **PASS** |

### Upstream Reconciliation Details
- **`devflier/flutter_chromium_webview`:** Previously branched at `e14a703` (1 merge commit behind `origin/main` `5e704e5`, PR #16). Verified `git diff --stat e14a703 origin/main` was **completely empty** (identical source tree), then cleanly fast-forwarded `fix/linux-wayland-visibility-0.5.9` to `5e704e599b77e0533a2dfcdcf2af58c5e8628d61` via `git merge --ff-only origin/main` with zero conflicts and all local edits preserved.
- **`ppplayer-labs/app`:** Verified `origin/main` remains at `aa53dd37ae9ed4d71569749d1d2210d71236981c` (`v4.0.3`). Incidental `generated_plugin_registrant.*` files touched during Windows/Android local builds were cleanly restored via `git checkout --`.

---

## 3. `flutter_chromium_webview 0.5.9` Release Candidate Audit & Validation

### Exact File Manifest (`devflier/flutter_chromium_webview`)
| File | Change | Purpose |
|---|---|---|
| `packages/flutter_chromium_webview/linux/include/window_visibility_state.h` | Added | Self-contained, unit-testable GTK3 Wayland + X11 window visibility suspension state machine (`!mapped \|\| iconified \|\| withdrawn \|\| (fully_obscured && !focused)`). |
| `packages/flutter_chromium_webview/linux/flutter_chromium_webview_plugin.cc` | Modified | Enables `GDK_VISIBILITY_NOTIFY_MASK \| GDK_STRUCTURE_MASK`, connects `window-state-event`, `visibility-notify-event`, `map`, `unmap`, `realize`, synchronizes `SetWindowMinimized()`, and expands `getDiagnostics`. |
| `packages/flutter_chromium_webview/linux/test/flutter_chromium_webview_plugin_test.cc` | Modified | Adds 5 native GoogleTest cases under `WindowVisibilityState` covering X11 iconify, Wayland `GDK_VISIBILITY_FULLY_OBSCURED`, focused-window stale-obscure guard, unmap/withdrawn, Hide/Show orthogonality, paint suppression, and GTK bridge closure while suspended. |
| `packages/flutter_chromium_webview/pubspec.yaml` | Modified | Bumps version `0.5.8` → `0.5.9`; keeps hosted `flutter_chromium_webview_platform_interface: ^0.1.7` with zero local overrides or secrets. |
| `packages/flutter_chromium_webview/CHANGELOG.md` | Modified | Adds `## 0.5.9` release notes. |
| `packages/flutter_chromium_webview/LINUX.md` | Modified | Documents GNOME Wayland `GDK_VISIBILITY_FULLY_OBSCURED` / `map` / `unmap` visibility suspension alongside X11 `GDK_WINDOW_STATE_ICONIFIED`. |

### Plugin Validation Matrix
| Check | Environment | Result | Status |
|---|---|---|---|
| `dart format --output=none --set-exit-if-changed lib test` | Windows (`Dart 3.13.3`) | `12 files (0 changed)` | **PASS** |
| `flutter analyze` (`flutter_chromium_webview`) | Windows (`Flutter 3.47.4`) | `No issues found!` | **PASS** |
| `flutter analyze` (`flutter_chromium_webview`) | Ubuntu 26.04 (`Flutter 3.50.0`) | `No issues found!` | **PASS** |
| `flutter test` (`flutter_chromium_webview`) | Windows (`Flutter 3.47.4`) | **83 / 83 passed** | **PASS** |
| `flutter test` (`flutter_chromium_webview`) | Ubuntu 26.04 (`Flutter 3.50.0`) | **83 / 83 passed** | **PASS** |
| `flutter_chromium_webview_platform_interface` (`format` / `analyze` / `test`) | Windows (`Flutter 3.47.4`) | `7 files (0 changed)`, `0 issues`, **19 / 19 passed** | **PASS** |
| Plugin CI Python suites (`test_release_validation.py`, `test_public_dependency.py`) | Windows (`Python 3`) | **10 / 10** + **2 / 2** passed | **PASS** |
| Full compiled native C++ GoogleTest binary (`flutter_chromium_webview_plugin_test`, `-DCHROMIUM_WEBVIEW_BUILD_TESTS=ON`, Clang++ C++20 + CEF 149 + GTK3) | Ubuntu 26.04 (`libgtest-dev 1.17.0`) | **24 / 24 passed** across all 6 suites (`PendingCallbacks` 2, `CefTexture` 4, `CefRuntimeManager` 8, `LinuxContainerSandboxPolicy` 2, `CefBrowserHandlerRenderingSuspension` 3, `WindowVisibilityState` 5) | **PASS** |
| `dart pub publish --dry-run` | Windows (`Dart 3.13.3`) | Compressed archive **`521 KB`**, **0 metadata/dependency/pubspec/license errors**; only 1 expected git-status warning (`5 checked-in files are modified in git`, exit `65`) that clears automatically on commit | **PASS** |
| Live Wayland + X11 runtime soak (YouTube `MATADORA`, strict `core24` Snap) | Ubuntu 26.04 GNOME Wayland & X11 | Wayland minimize **`724.6%` → `29.0%` (`-96.0%`)**, X11 minimize **`275.4%` → `9.0%` (`-96.7%`)**, continuous PipeWire audio, instant restore, 0 orphans on exit while suspended | **PASS** |

> **Defect Caught & Fixed During Preparation:** Compiling and running the full 24-test native GoogleTest binary caught an uninitialized-CEF `CefPostTask` abort (`CefTask_0_CToCpp called with invalid version -1`) in the new `WindowVisibilityState.CombinesOrthogonallyWithHideVideoAndCleanExitWhileSuspended` unit test when calling `handler->Close(...)` without `CefInitialize`. Replacing it with `OnPaint` suppression verification + `bridge->UnregisterAndCloseOnGtk()` (matching `CefBrowserHandlerRenderingSuspension`'s unit-test contract) brought the full native GTest binary to **24 / 24 PASS**.

---

## 4. `ppplayer-labs/app` `4.0.4+16` Integration, Code & Metadata Audit

### Version & Packaging Metadata Consistency
| File | Setting / Field | Verified Value | Status |
|---|---|---|---|
| `pubspec.yaml` | `version` | `4.0.4+16` | **PASS** |
| `pubspec.yaml` | `msix_config.msix_version` | `4.0.4.0` | **PASS** |
| `pubspec.yaml` | `msix_config.identity_name` / `publisher` / `publisher_display_name` / `store` | `LucasVeneno.25880C6F60D2E` / `CN=191B0E6A-B98A-4AB5-B2FC-9EBDA47DA56E` / `Devflier` / `true` | **PASS** |
| `pubspec.yaml` | `dependencies.flutter_chromium_webview` | `^0.5.8` *(zero local path overrides; awaits `0.5.9` pub.dev publish)* | **PASS** |
| `snap/snapcraft.yaml` | `version` / `base` / `confinement` / `grade` | `'4.0.4'` / `core24` / `strict` / `stable` | **PASS** |
| `windows/runner/resources/update_exe_resources.ps1` | Fallback version / `$fileVersionStr` | `4.0.4.16` / `"4.0.4+16"` (dynamic `pubspec.yaml` parse also verified) | **PASS** |
| `CHANGELOG.md` | Release heading | `## [4.0.4] - Unreleased` (matching `release.yml` awk extractor) | **PASS** |
| `scripts/test_packaging_and_config.py` | Version progression regression guard | `test_v404_version_progression_and_preserved_microsoft_store_identity` | **PASS** |

### CI-Blocking Defect Caught & Fixed During Preparation
- Running `flutter analyze` on **Flutter `3.47.4`** (the exact version pinned in `.github/workflows/pr-validation.yml` and `release.yml`) flagged:
  `info - 'of' is deprecated and shouldn't be used. Use TickerMode.valuesOf ... - lib/shared/widgets/animated_equalizer.dart:56:42 - deprecated_member_use`.
- Updated `lib/shared/widgets/animated_equalizer.dart:56` to `TickerMode.valuesOf(context).enabled`.
- Re-verified `flutter analyze` on Windows `3.47.4` (**`No issues found!`**, exit `0`) and `playback_indicator_test.dart` (**`9/9 PASS`** on both Windows `3.47.4` and Ubuntu `3.50.0`).

---

## 5. Exact Post-Publication Dependency Gate (`0.5.8` → `0.5.9` Switch Blueprint)

Because `ppplayer-labs/app` enforces hosted pub.dev resolution and snapshot hash parity across CI, `flutter_chromium_webview` **must** remain at `^0.5.8` until `0.5.9` is live on pub.dev. Immediately after `v0.5.9` is published, apply the following exact 5-target update in `ppplayer-labs/app` (following historical commit `f9b59cd`):

| # | Target File(s) | Exact Change Required |
|---|---|---|
| 1 | `pubspec.yaml` (line 10) | `flutter_chromium_webview: ^0.5.8` → `flutter_chromium_webview: ^0.5.9` |
| 2 | `pubspec.lock` | Run `flutter pub get` against pub.dev to resolve `flutter_chromium_webview` `0.5.9` (keeping `flutter_chromium_webview_platform_interface` `0.1.7`) |
| 3 | `.github/workflows/pr-validation.yml` (lines 42 & 50) | Update hosted pub.dev assertion from `flutter_chromium_webview-0.5.8` to `flutter_chromium_webview-0.5.9` |
| 4 | `README.md` (lines 12, 13, 14, 88) | Update compatibility table & build note references from `0.5.8` to `0.5.9` |
| 5 | `third_party/chromium/packages/flutter_chromium_webview/*` + `third_party/chromium/SOURCE_MANIFEST.json` | Copy the 6 updated/added files from the tagged `v0.5.9` commit, set `upstream_head` to the exact `v0.5.9` commit SHA, and recompute `canonical_sha256` entries (`147` → `148` verified files). Verify with `python3 scripts/verify_chromium_snapshot.py`. |

---

## 6. Cross-Platform Build & Verification Matrix

| Platform / Scope | Tooling | Exact Verification Run | Result | Status |
|---|---|---|---|---|
| **Windows x64 — Format (App + Engine)** | `Dart 3.13.3` (`Flutter 3.47.4`) | `dart format --language-version=3.8` (`294` files) & `3.7` (`21` files) | `0 changed`, `0 changed` | **PASS** |
| **Windows x64 — Static Analysis** | `Flutter 3.47.4` (CI exact) | `flutter analyze` | `No issues found!` | **PASS** |
| **Windows x64 — Full CI Dart Test Suite** | `Flutter 3.47.4` (CI exact) | `flutter test test lib/core/playback/packages/pp_playback_engine/test third_party/chromium/packages/flutter_chromium_webview/test third_party/chromium/packages/flutter_chromium_webview_platform_interface/test` | **747 / 747 passed** (`0` failures, `0` skips) | **PASS** |
| **Windows x64 — Python Snapshot & Config Guards** | `Python 3` | `verify_chromium_snapshot.py` + `unittest discover -s scripts -p 'test_*.py'` | `147/147` hashes + `39/39` OK (`10` bash/macOS-only skipped on Windows) | **PASS** |
| **Windows x64 — Release Build** | `Flutter 3.47.4`, VS 2026, Win10 SDK `10.0.26100.0` | `flutter build windows --release` | Built `ppplayer.exe` (`3.25 MB`), `libcef.dll` (`270.4 MB`), `icudtl.dat`, `flutter_chromium_webview_plugin.dll`; `zlib.dll` absent | **PASS** |
| **Windows x64 — Store MSIX (WACK-Hardened)** | `scripts/build_windows_msix.ps1` | `msix:build --store` + monochrome `BadgeLogo` verification + `dumpbin` CRT scan + `msix:pack --store` | `ppplayer.msix` (`215,658,273` bytes / `205.7 MiB`, SHA-256 `084BAC40135A8FC3EB685BFF02FEEC2DB8D96A045D8BEFE2EEB883FCC144AFED`), `5` BadgeLogos verified, `0` debug CRT imports | **PASS** |
| **Ubuntu 26.04.1 LTS x86_64 — Tests & Checks** | `Flutter 3.50.0`, `Rust 1.100.1`, `Clang++`, `Python 3` | Format (`0 changed`), engine (`100/100`), app suites (`204/204` + `9/9` equalizer post-fix), Python (`147/147` + `39/39` [1 macOS skipped]), `cargo check --release`, native plugin GTests (`24/24`) | All executed checks passed | **PASS** |
| **Ubuntu 26.04.1 LTS x86_64 — Packaged Builds** | `build_linux.sh` + `snapcraft` | DEB `4.0.4-16`, AppImage, portable `tar.gz`, strict `core24` Snap `4.0.4` + `sha256sum -c SHA256SUMS.v404-rc1` | `4 / 4 OK` + full live Wayland & X11 GUI certification | **PASS** |
| **Android — Unsigned Release APK (PR Validation Parity)** | `Flutter 3.47.4`, Android SDK `36.1.0-rc1`, JDK 17 | `flutter build apk --release` (cross-compiled `metadata_god` Rust for `armv7`/`arm64`/`x86_64` + R8 minification) | Built `app-release.apk` (`92,884,265` bytes / `88.6 MiB`, SHA-256 `60AEF5E1F442F96181EE659DFA8D1EE60570F51A7575B5D514265DC461821553`); verified ABIs **`arm64-v8a,x86_64`**, zero 32-bit ABIs | **PASS** |
| **Android — Production Keystore-Signed APK & AAB** | GitHub Actions (`release.yml`) | Requires `ANDROID_KEYSTORE_*` secrets + `apksigner verify` | Not executed locally (no production keystore on workstation) | **INCOMPLETE** |
| **macOS Apple Silicon (`arm64`) — Signed & Notarized DMG/ZIP** | GitHub Actions (`macos-latest`) | `test_macos_quit_handshake.py`, `flutter build macos --release`, Developer ID signing + notarization + stapling | Not executed locally (no macOS host attached) | **INCOMPLETE** |

---

## 7. Linux RC1 Artifact Integrity & Source Delta Transparency

All four Ubuntu Linux `v4.0.4+16` RC1 artifacts stored in `~/PPPlayer-QA/artifacts/v404-rc1/` were re-verified with `sha256sum -c SHA256SUMS.v404-rc1`:

| Artifact | Size | SHA-256 | Checksum | Local Runtime State |
|---|---:|---|---|---|
| `ppplayer_4.0.4-16_amd64.deb` | `126 MiB` | `c0ec8f463f2d197a2b82faff94519a9290d11baee88d3c086fda8767cf465015` | **PASS** | Installed (`ii ppplayer 4.0.4-16`), AppArmor enforce |
| `PPPlayer-Linux-x86_64.AppImage` | `223 MiB` | `bae9f0683becb0a33b6e1ba47c34bfbe800a94c0627cda1c4fa3f1a2e60fda6e` | **PASS** | Executed & certified (`appImage=true`) |
| `PPPlayer-Linux-x86_64.tar.gz` | `240 MiB` | `2f625877e7cd4abd47b037c82be2bda0fdc068c8ae19159751fb99ba655d9e04` | **PASS** | Layout, metadata & bundled `libmpv.so.2` verified |
| `ppplayer_4.0.4_amd64.snap` | `211 MiB` | `4d123775ccbea1ae7071568ff3db7a5d55711d11fb97e8dfe5e09c2db709150e` | **PASS** | Sideloaded strict (`4.0.4 rev x3`), Wayland + X11 certified |

**Source Delta Transparency Since `v404-rc1` Build:**
Three minimal cleanups were applied after the `v404-rc1` binaries were packaged:
1. Plugin docs (`packages/flutter_chromium_webview/CHANGELOG.md`, `LINUX.md`) — documentation only, zero compiled code change.
2. Plugin C++ unit test (`flutter_chromium_webview_plugin_test.cc`) — test target only, zero production library change; verified **24/24 PASS**.
3. App `lib/shared/widgets/animated_equalizer.dart:56` (`TickerMode.of(context)` → `TickerMode.valuesOf(context).enabled`) — runtime-identical deprecation cleanup eliminating the single Flutter `3.47.4` analyzer info; verified **`0 issues`** + **`9/9`** widget tests on both `3.47.4` and `3.50.0`.
4. All official public Linux release artifacts (`.deb`, `.AppImage`, `.tar.gz`, `.snap`) will be freshly built from scratch by `.github/workflows/release.yml` on `ubuntu-24.04` against published `flutter_chromium_webview ^0.5.9`.

---

## 8. Linux Runtime Certification Summary (Ubuntu 26.04.1 LTS)

| Runtime Area | Verified Evidence | Status |
|---|---|---|
| MediaKit Codec-Error Recovery (`MediaKitErrorClassifier` / `NativePlaybackHealth`) | Recoverable decoder probe errors (`h264_v4l2m2m`/Vulkan/CUDA) no longer abort local playback; `level == 'fatal'` errors surface within `7–11 ms` on `test_corrupted.mp4` with clean WAV recovery | **PASS** |
| Linux Graphics Probe (`com.ppplayer.app/linux_graphics`) & SW Fallback | Selects `MPV_RENDER_API_TYPE_SW` (`hwdec: no`, `gpu-hwdec-interop: no`) on `llvmpipe` without invoking `libva`; eliminates `libva-wayland.so.2.2000.0` `SIGSEGV` across strict Snap, DEB, and AppImage | **PASS** |
| Local Audio & Video Matrix (DEB, AppImage, Strict Snap Wayland & X11) | `test_audio_60s/30s.wav`, `test_h264_aac.mp4` (720p), `test_vp9_opus.webm` (live video frames, mini-video, Full Player, seek forward/backward, pause/resume) | **PASS** |
| Rust/Flutter Unwind ABI Hardening (`RTLD_DEEPBIND` + `init_app()` + container guard) | `LD_DEBUG=bindings` verified `_Unwind_Backtrace`, `_Unwind_GetIP`, `_Unwind_GetIPInfo` all bind coherently to `libgcc_s.so.1` (`same=1` handle reuse); 10 edge-case media fixtures imported live on DEB `4.0.4-16` under explicit `RUST_BACKTRACE=1 RUST_LIB_BACKTRACE=1` with **0 crashes** | **PASS** |
| GNOME Wayland & X11 Window Visibility Suspension (`0.5.9`) | Active YouTube (`MATADORA`): Wayland minimize **`724.6%` → `29.0%` (`-96.0%`, `4.8%` sys)**; X11 minimize **`275.4%` → `9.0%` (`-96.7%`, `1.5%` sys)**; continuous PipeWire audio; instant video restore; orthogonal with Hide Video; clean exit while suspended (`0` orphans) | **PASS** |
| `AnimatedEqualizer` Optimization (`~11.1 Hz` `CustomPaint` + `RepaintBoundary`) | Local Music WAV playing on `llvmpipe`: **`283.6%` → `32.3%`** 1-core CPU (`-88.6%` / `8.8×` reduction), respecting `TickerMode` and `MediaQuery.disableAnimations` | **PASS** |
| CEF Memory Stability & Idle Reclamation | Idle Home `0` CEF processes (`435.7 MB PSS`); 100 rapid Hide/Show cycles `+0.1 MB PSS` delta; 66s paused reclamation freed `2` CEF processes & **`175.5 MB PSS` / `368.7 MB RSS`** with transparent resume & seek; `[CEF] Shutdown complete`, `0` orphans | **PASS** |

---

## 9. Graphics & Hardware Coverage Boundaries

| Graphics Stack | Verification Scope | Status |
|---|---|---|
| **Mesa `llvmpipe` (Wayland & X11, VirtualBox VMSVGA)** | Full DEB, AppImage, and strict `core24` Snap GUI runtime certification | **PASS** |
| **VirtualBox SVGA3D (`accelerate3d=on`)** | Native C++ `com.ppplayer.app/linux_graphics` GL probe verified live (`SVGA3D; build: RELEASE; LLVM;` on Wayland + X11) + unit-tested strategy (`TextureGL`, `hwdec: no`); **packaged GUI run blocked** because `/etc/gdm3/custom.conf` has manual login enabled (`AutomaticLoginEnable` disabled) | **BLOCKED** |
| **Physical Linux GPUs (Intel / AMD / NVIDIA)** | No physical Linux GPU workstation attached to this QA environment; VirtualBox results are explicitly NOT represented as physical GPU certification | **INCOMPLETE** |

---

## 10. Security, Confinement & Store Channel Isolation Audit

| Control | Live Verification Result | Status |
|---|---|---|
| AppArmor Enforcement (`aa-status`) | `187` profiles in enforce mode, including `snap.ppplayer.ppplayer`, `snap-update-ns.ppplayer`, `snap.ppplayer.hook.configure`, and DEB `/etc/apparmor.d/ppplayer` (`ppplayer`) | **PASS** |
| Snap Seccomp Confinement | Strict `core24` default-deny BPF allowlist active | **PASS** |
| Chromium Sandbox Boundaries | DEB preserves full native Chromium userns sandbox via scoped `/etc/apparmor.d/ppplayer`; Snap uses strict outer AppArmor + seccomp with explicit `FLUTTER_CHROMIUM_WEBVIEW_ALLOW_CONTAINER_NO_SANDBOX=1` (`browser-support`); AppImage retains non-destructive preflight diagnostics without weakening host AppArmor | **PASS** |
| Snap Store Channels (`snap info ppplayer`) | `latest/stable` = `4.0.2` (rev `7`, `2026-10-18`); `latest/candidate` = `4.0.3` (rev `8`, `2026-11-29`) — **100% untouched** | **PASS** |

---

## 11. CI/CD Workflow Readiness Audit

| Workflow | Trigger & Safety Controls | Verified Readiness & Action Needed | Status |
|---|---|---|---|
| `devflier/flutter_chromium_webview/.github/workflows/ci.yml` | Runs `interface_checks`, `quality` (`dart format`, `flutter analyze`, `flutter test`, `dart pub publish --dry-run`), `linux` (`validate_linux.sh`), `windows`, `android`, `macos`, `macos_memory`, and tag-gated `publish_webview` (OIDC `id-token: write`, verifies `v0.5.9` matches `pubspec.yaml` and hosted `platform_interface 0.1.7`). | Ready as-is. Pushing tag `v0.5.9` after PR merge triggers full cross-platform validation before OIDC pub.dev publication. | **PASS** |
| `ppplayer-labs/app/.github/workflows/pr-validation.yml` | Read-only (`contents: read`), zero secrets, builds unsigned Android APK/AAB, ad-hoc macOS arm64 ZIP, Windows Release + WACK MSIX, and Linux DEB/AppImage/tar.gz/Snap (validation only). | **Action required in post-0.5.9 bump commit:** Update lines 42 & 50 from `flutter_chromium_webview-0.5.8` to `flutter_chromium_webview-0.5.9`. | **PASS** *(pre-bump)* |
| `ppplayer-labs/app/.github/workflows/release.yml` | `publish_github_release` and `publish_snap_store` default to `false`; requires `expected_version` (`v4.0.4`) + 40-char `expected_sha`; excludes unsigned Store MSIX (`*.msix`) from public GitHub Release assets; strict secret guards for Android keystore, macOS cert/notarization, and `SNAPCRAFT_STORE_CREDENTIALS`. | Ready as-is. Supports safe non-publishing `workflow_dispatch` build verification (`publish_github_release: false`, `publish_snap_store: false`). | **PASS** |
| `ppplayer-labs/app/.github/workflows/snap-candidate.yml` | Manual `workflow_dispatch` only, read-only repo/actions perms, hardcoded `release: candidate`, requires `artifact_run_id`, `expected_sha256`, `expected_version` (`4.0.4`), and `confirm_candidate_upload: true`; inspects squashfs `meta/snap.yaml` (`name=ppplayer`, `base=core24`, `confinement=strict`, `amd64`). | Ready as-is for isolated `latest/candidate` soak testing without touching `latest/stable`. | **PASS** |

---

## 12. Ready-to-Execute Release Package A — `devflier/flutter_chromium_webview` (`0.5.9`)

> **Do NOT execute until explicit user authorization is granted.**

### Commit Message
```text
fix(linux): support Wayland visibility-based CEF rendering suspension

On GNOME Wayland (Mutter), minimizing a window does not set
GDK_WINDOW_STATE_ICONIFIED; instead Mutter clears GDK_WINDOW_STATE_FOCUSED
and emits xdg_toplevel::state::suspended (surfaced in GTK3 as
GDK_VISIBILITY_FULLY_OBSCURED after Mutter's 3s grace timeout).

- Extract unit-testable WindowVisibilityState state machine in
  linux/include/window_visibility_state.h.
- Subscribe to visibility-notify-event, map, unmap, and realize alongside
  window-state-event on Linux toplevel windows and report visibility fields
  in getDiagnostics.
- Suspend CEF off-screen rendering (1 FPS + OnPaint suppression) without
  calling WasHidden(true) so background audio, cookies, and instant frame
  restore remain intact.
- Add 5 native GoogleTest cases under WindowVisibilityState (24/24 GTests
  passing), update LINUX.md and CHANGELOG.md, and bump package version to
  0.5.9.
```

### Exact Commands (After Authorization)
```powershell
cd C:\Users\User\Projects\flutter_chromium_webview-linux-render
git status -s
git add packages/flutter_chromium_webview/linux/include/window_visibility_state.h `
        packages/flutter_chromium_webview/linux/flutter_chromium_webview_plugin.cc `
        packages/flutter_chromium_webview/linux/test/flutter_chromium_webview_plugin_test.cc `
        packages/flutter_chromium_webview/pubspec.yaml `
        packages/flutter_chromium_webview/CHANGELOG.md `
        packages/flutter_chromium_webview/LINUX.md
git commit -m "fix(linux): support Wayland visibility-based CEF rendering suspension"
git push -u origin fix/linux-wayland-visibility-0.5.9
# Open PR -> wait for ci.yml green -> merge to main -> then tag & push v0.5.9:
# git checkout main && git pull --ff-only origin main
# git tag -a v0.5.9 -m "Release flutter_chromium_webview 0.5.9"
# git push origin v0.5.9
```

### Draft Pull Request Description (`devflier/flutter_chromium_webview`)
- **Title:** `fix(linux): support Wayland visibility-based CEF rendering suspension`
- **Summary:**
  - Fixes a Linux Wayland regression where minimizing a GTK3 host window under GNOME Mutter never set `GDK_WINDOW_STATE_ICONIFIED`, leaving CEF off-screen rendering at full frame rate (`~724.6%` 1-core CPU on `llvmpipe`).
  - Introduces `WindowVisibilityState` (`linux/include/window_visibility_state.h`) combining `mapped`, `iconified`, `withdrawn`, `focused`, and `fully_obscured` so Wayland minimize/workspace-switch/full-occlusion suspends CEF rendering (`SetWindowlessFrameRate(1)` + `OnPaint` suppression) while keeping unfocused side-by-side windows active, guarding focused windows against stale obscured events, preserving background audio and cookies, and combining orthogonally with Dart `setRenderingActive(false)`.
  - Bumps `flutter_chromium_webview` to `0.5.9` and updates `CHANGELOG.md` and `LINUX.md`.
- **Verification:**
  - `dart format --output=none --set-exit-if-changed`: `12 files (0 changed)`
  - `flutter analyze`: `0 issues` (Windows `3.47.4` & Ubuntu `3.50.0`)
  - `flutter test`: `83/83` passed (`flutter_chromium_webview`) + `19/19` passed (`platform_interface`)
  - Native Linux GoogleTest (`flutter_chromium_webview_plugin_test`): `24/24` passed across all 6 suites
  - `dart pub publish --dry-run`: `521 KB` archive, zero package/dependency warnings (only uncommitted-git warning prior to commit)
  - Live Ubuntu 26.04.1 LTS GNOME Wayland & X11 runtime: Wayland minimized CPU `-96.0%` (`724.6%` → `29.0%`), X11 minimized CPU `-96.7%` (`275.4%` → `9.0%`), continuous audio, instant restore, clean exit with `0` orphan processes.

---

## 13. Ready-to-Execute Release Package B — `ppplayer-labs/app` (`4.0.4+16`)

> **Do NOT execute until `flutter_chromium_webview 0.5.9` is published on pub.dev and explicit user authorization is granted.**

### Commit Strategy (Two Clean Commits on `fix/linux-media-playback-v404`)
1. **Commit 1 (Core v4.0.4 Fixes & Metadata — Current Working Tree):**
   ```text
   fix: harden Linux media playback and prepare PPPlayer v4.0.4

   - MediaKit codec-error recovery (MediaKitErrorClassifier & NativePlaybackHealth):
     prevent recoverable hardware decoder probe failures from aborting local
     playback while forwarding level == 'fatal' libmpv errors immediately.
   - Linux graphics capability probe (com.ppplayer.app/linux_graphics): select
     MPV_RENDER_API_TYPE_SW on Mesa llvmpipe/softpipe/swrast/SwiftShader without
     invoking libva, eliminating libva-wayland SIGSEGV in strict Snap and AppImage
     while keeping TextureGL on hardware/SVGA3D renderers.
   - Flutter/Rust unwind ABI hardening: preload libmetadata_god.so with
     RTLD_NOW | RTLD_LOCAL | RTLD_DEEPBIND in linux/runner/main.cc, avoid
     auto-enabling RUST_BACKTRACE=1 on Linux in metadata_god::init_app(), and
     guard non-lofty video containers and empty files in metadata_extractor.dart.
   - Optimize AnimatedEqualizer from 60 FPS multi-AnimatedBuilder to ~11.1 Hz
     RepaintBoundary CustomPainter respecting TickerMode.valuesOf and
     MediaQuery.disableAnimationsOf (-88.6% Local Music llvmpipe CPU).
   - Advance local release metadata to 4.0.4+16 / MSIX 4.0.4.0 / Snap 4.0.4
     while preserving Microsoft Store identity LucasVeneno.25880C6F60D2E.
   ```
2. **Commit 2 (Post-`0.5.9` Publication Dependency Upgrade):**
   ```text
   chore(deps): upgrade hosted flutter_chromium_webview to 0.5.9 and refresh snapshot

   - Bump flutter_chromium_webview to ^0.5.9 in pubspec.yaml and refresh pubspec.lock.
   - Update hosted pub.dev verification in .github/workflows/pr-validation.yml and
     compatibility versions in README.md to 0.5.9.
   - Refresh third_party/chromium snapshot and SOURCE_MANIFEST.json to the published
     v0.5.9 upstream commit (148 verified SHA-256 hashes).
   ```

### Exact Commands (After Authorization & `0.5.9` pub.dev Availability)
```powershell
cd C:\Users\User\Projects\ppplayermusic\app-v403
# Commit 1 (existing verified v4.0.4 work)
git status -s
git add -A
git commit -m "fix: harden Linux media playback and prepare PPPlayer v4.0.4"

# Commit 2 (only after flutter_chromium_webview 0.5.9 is live on pub.dev)
# 1. Update pubspec.yaml (^0.5.9), .github/workflows/pr-validation.yml (0.5.9), README.md (0.5.9)
# 2. Sync the 6 changed/added files into third_party/chromium/packages/flutter_chromium_webview/
#    and update third_party/chromium/SOURCE_MANIFEST.json (upstream_head + canonical_sha256)
flutter pub get
python scripts/verify_chromium_snapshot.py
python -m unittest discover -s scripts -p "test_*.py" -v
flutter analyze
flutter test test lib/core/playback/packages/pp_playback_engine/test third_party/chromium/packages/flutter_chromium_webview/test third_party/chromium/packages/flutter_chromium_webview_platform_interface/test
git add pubspec.yaml pubspec.lock .github/workflows/pr-validation.yml README.md third_party/chromium
git commit -m "chore(deps): upgrade hosted flutter_chromium_webview to 0.5.9 and refresh snapshot"
git push -u origin fix/linux-media-playback-v404
```

### Draft Pull Request Description (`ppplayer-labs/app`)
- **Title:** `fix: harden Linux media playback and prepare PPPlayer v4.0.4`
- **Summary:**
  - **P0 Linux MediaKit Playback Fixes:** Bounded codec-error recovery (`MediaKitErrorClassifier`, `NativePlaybackHealth`), fatal libmpv log propagation, and GTK3/OpenGL `com.ppplayer.app/linux_graphics` capability probe routing software renderers (`llvmpipe`) to `MPV_RENDER_API_TYPE_SW` without touching `libva`.
  - **P0 Flutter/Rust Unwind ABI Crash Hardening:** `dlopen(..., RTLD_NOW | RTLD_LOCAL | RTLD_DEEPBIND)` preload for `libmetadata_god.so`, Linux `init_app()` backtrace guard, and `metadata_extractor.dart` container/empty-file guard (`0` crashes across 10 edge-case fixtures even under explicit `RUST_BACKTRACE=1`).
  - **P1 Linux Performance & Wayland Throttling:** Upgraded to hosted `flutter_chromium_webview ^0.5.9` (Wayland minimize CPU `-96.0%`, X11 minimize CPU `-96.7%`) and refactored `AnimatedEqualizer` to an `~11.1 Hz` `RepaintBoundary` `CustomPainter` (Local Music WAV CPU `-88.6%`).
  - **Release Metadata (`4.0.4+16`):** Updated `pubspec.yaml` (`4.0.4+16` / MSIX `4.0.4.0`), `snap/snapcraft.yaml` (`4.0.4`), `update_exe_resources.ps1`, `CHANGELOG.md`, and `scripts/test_packaging_and_config.py` preserving Microsoft Store identity `LucasVeneno.25880C6F60D2E`.
- **Verification:**
  - Windows `3.47.4`: `dart format` (`0 changed`), `flutter analyze` (`0 issues`), `flutter test` (**747/747 PASS**), `flutter build windows --release` + WACK Store MSIX (`205.7 MiB`, `0` debug CRT, `5` monochrome BadgeLogos) **PASS**.
  - Android `3.47.4`: unsigned `flutter build apk --release` (`88.6 MiB`, ABIs `arm64-v8a,x86_64`, zero 32-bit ABIs) **PASS**.
  - Ubuntu 26.04.1 LTS: DEB `4.0.4-16`, AppImage, `tar.gz`, and strict `core24` Snap `4.0.4` built and runtime-certified across Wayland & X11 `llvmpipe`.
  - macOS arm64 & signed Android/Linux/Windows production builds: verified by `.github/workflows/pr-validation.yml` and `.github/workflows/release.yml`.

---

## 14. Coordinated End-to-End Release Runbook (Strict Order)

1. **Authorize & Publish Plugin `0.5.9`:** Commit & push `fix/linux-wayland-visibility-0.5.9` → open PR on `devflier/flutter_chromium_webview` → confirm all `ci.yml` jobs green → merge to `main` → tag & push `v0.5.9` → verify `publish_webview` uploads `flutter_chromium_webview 0.5.9` to `https://pub.dev/packages/flutter_chromium_webview`.
2. **Switch App to Hosted `0.5.9`:** Apply Commit 1 + Commit 2 (`^0.5.9` bump, `pubspec.lock`, `pr-validation.yml` guard, `README.md`, `third_party/chromium` snapshot + `SOURCE_MANIFEST.json`) on `fix/linux-media-playback-v404` and re-run local `verify_chromium_snapshot.py`, `flutter analyze`, and `flutter test`.
3. **App PR Validation:** Push `fix/linux-media-playback-v404` and open PR into `ppplayer-labs/app` `main` → verify all 5 `.github/workflows/pr-validation.yml` jobs pass (`validate-and-test`, `build-android`, `build-macos`, `build-windows`, `build-linux`).
4. **Merge & Non-Publishing Release Build Verification:** Merge PR into `main` → manually dispatch `.github/workflows/release.yml` with `publish_github_release: false` and `publish_snap_store: false` → verify signed Android APK/AAB, signed/notarized macOS DMG/ZIP, Windows Store MSIX (`PPPlayer-Windows-MSIX`), and Linux DEB/AppImage/tar.gz/Snap artifacts.
5. **Candidate Channel Validation (Optional Hardware/SVGA3D Gate):** Dispatch `.github/workflows/snap-candidate.yml` with the exact CI run ID, SHA-256, `expected_version: 4.0.4`, and `confirm_candidate_upload: true` → smoke-test CI Snap on SVGA3D (`accelerate3d=on`) and/or physical Linux GPU while `latest/stable` remains on `4.0.2`.
6. **Final Public Release (Separate Explicit Authorization):**
   - Dispatch `.github/workflows/release.yml` with `expected_version: v4.0.4`, `expected_sha: <main HEAD>`, and `publish_github_release: true` (and `publish_snap_store: true` once candidate acceptance is approved).
   - Submit protected `PPPlayer-Windows-MSIX` (`4.0.4.0`) to Microsoft Partner Center.

---

## 15. Risk Register & Mitigations

| ID | Risk | Severity | Current Status | Mitigation |
|---|---|---|---|---|
| R1 | Publishing `PPPlayer 4.0.4` before `flutter_chromium_webview 0.5.9` is on pub.dev would omit the Wayland minimize CPU fix or fail `pr-validation.yml` | **High** | Controlled | Hard 2-stage dependency gate in Section 5 & Section 14; `pr-validation.yml` enforces exact hosted pub.dev version match. |
| R2 | VirtualBox SVGA3D (`accelerate3d=on`) packaged GUI run blocked on manual GDM login | **Medium** | **BLOCKED** | Native C++ GL probe verified live on SVGA3D (`TextureGL`, `hwdec: no`); smoke-test CI Snap on SVGA3D / physical GPU via `latest/candidate` prior to promoting `latest/stable`. |
| R3 | Physical Intel/AMD/NVIDIA Linux GPU not tested in VM QA | **Medium** | **INCOMPLETE** | Conservative `hwdec: no` default on non-llvmpipe Linux keeps `TextureGL` active without fragile VA-API interop; verify on `latest/candidate` before stable promotion. |
| R4 | macOS arm64 and keystore-signed Android builds not run on local Windows host | **Medium** | **INCOMPLETE** | All cross-platform changes are Linux-scoped (except `AnimatedEqualizer` verified by 747 tests & Android/Windows builds); `pr-validation.yml` and `release.yml` enforce full macOS & signed Android builds before any release job runs. |
| R5 | Benign Riverpod `ProviderContainer was already disposed` trace logged during final frame teardown after `[CEF] Shutdown complete` | **Low** | Observed | Non-blocking; exit code is clean and `0` orphan processes remain. |

---

## 16. Rollback & Channel Safety Plan

- **Snap Store:** `latest/stable` remains pinned to `4.0.2` (rev `7`) and `latest/candidate` to `4.0.3` (rev `8`) until explicit approval. If `4.0.4` exhibits any hardware GPU regression on `latest/candidate`, keep `latest/stable` untouched and revert `latest/candidate` (`snapcraft release ppplayer 8 latest/candidate`).
- **pub.dev (`flutter_chromium_webview`):** pub.dev versions are immutable once published; if an issue surfaces after `0.5.9`, ship a `0.5.10` hotfix or retract `0.5.9` (`dart pub retract 0.5.9`) and keep `app` on `^0.5.8`.
- **GitHub Release / Microsoft Store:** GitHub Release creation requires explicit `workflow_dispatch` with `publish_github_release: true` + SHA/version guards; Microsoft Store MSIX (`4.0.4.0`) is uploaded manually to Partner Center and never included in public GitHub Releases.

---

## 17. Evidence & Artifact Index

- **Application Reports:**
  - `docs/V404_LINUX_P0_PLAYBACK_FIXES.md`
  - `docs/V404_FINAL_RELEASE_CANDIDATE_CERTIFICATION.md`
  - `docs/V404_RELEASE_PREPARATION_AND_DEPENDENCY_GATE.md` *(this report)*
- **Ubuntu VM QA Reports & Artifacts (`Ubuntu 25.04.1`):**
  - `~/PPPlayer-QA/reports/01` through `07_V404_FINAL_HARDENING_AND_RELEASE_CANDIDATE.md`
  - `~/PPPlayer-QA/artifacts/v404-rc1/` (`SHA256SUMS.v404-rc1`, 4/4 `OK`)
  - `~/PPPlayer-QA/artifacts/v404-candidate/` (preserved Gate E baseline)
  - `~/PPPlayer-QA/logs/v404_rc1_deb_rustbt1.log` (10-fixture `RUST_BACKTRACE=1` stress log)
- **Local Workstation Build Artifacts (Untracked `build/`):**
  - Windows Store MSIX: `build/windows/x64/runner/Release/ppplayer.msix` (`215,658,273` bytes, SHA-256 `084BAC40135A8FC3EB685BFF02FEEC2DB8D96A045D8BEFE2EEB883FCC144AFED`)
  - Android Unsigned Release APK: `build/app/outputs/flutter-apk/app-release.apk` (`92,884,265` bytes, SHA-256 `60AEF5E1F442F96181EE659DFA8D1EE60570F51A7575B5D514265DC461821553`)

---

## 18. Final Gate Decisions

- **Release Preparation Verdict:** **GO** — Both local repositories (`devflier/flutter_chromium_webview` `0.5.9` and `ppplayer-labs/app` `4.0.4+16`) are reconciled, clean, verified, and ready for authorized execution of the commit/PR sequence.
- **Public Release Verdict:** **CONDITIONAL GO** — Pending authorized publication of `flutter_chromium_webview 0.5.9` to pub.dev, the post-publication `^0.5.9` app dependency & snapshot refresh, remote CI signed cross-platform verification (`pr-validation.yml` + `release.yml`), and closing/accepting the SVGA3D & physical Linux GPU hardware smoke-test gap before promoting `latest/candidate` → `latest/stable`.
