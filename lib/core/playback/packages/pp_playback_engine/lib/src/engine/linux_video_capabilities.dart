import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Runtime graphics capabilities probed from the Linux desktop session.
@immutable
class LinuxGraphicsCapabilities {
  const LinuxGraphicsCapabilities({
    this.displayBackend = 'unknown',
    this.glRenderer,
    this.glVendor,
    this.libglAlwaysSoftware = false,
    this.galliumDriver,
    this.isSnap = false,
    this.isAppImage = false,
    this.probeSucceeded = false,
  });

  /// GTK display backend: `'wayland'`, `'x11'`, or `'unknown'`.
  final String displayBackend;

  /// OpenGL `GL_RENDERER` string, or null if unavailable.
  final String? glRenderer;

  /// OpenGL `GL_VENDOR` string, or null if unavailable.
  final String? glVendor;

  /// Whether `LIBGL_ALWAYS_SOFTWARE` is enabled (`1`/`true`/`yes`).
  final bool libglAlwaysSoftware;

  /// Value of `GALLIUM_DRIVER` environment variable, if set.
  final String? galliumDriver;

  /// Whether running inside a Snap package (`SNAP` env var present).
  final bool isSnap;

  /// Whether running inside an AppImage (`APPIMAGE` env var present).
  final bool isAppImage;

  /// Whether the native Linux OpenGL/GDK probe returned data.
  final bool probeSucceeded;

  bool get isWayland => displayBackend.toLowerCase() == 'wayland';

  /// True when the renderer is confirmed to be a CPU/software rasterizer.
  bool get isSoftwareRenderer {
    if (libglAlwaysSoftware) return true;
    final driver = galliumDriver?.trim().toLowerCase() ?? '';
    if (driver == 'llvmpipe' || driver == 'softpipe' || driver == 'swrast') {
      return true;
    }
    final renderer = glRenderer?.toLowerCase() ?? '';
    return renderer.contains('llvmpipe') ||
        renderer.contains('softpipe') ||
        renderer.contains('swrast') ||
        renderer.contains('software rasterizer') ||
        renderer.contains('swiftshader');
  }

  /// True when running on a paravirtualized VM GPU (e.g. VirtualBox SVGA3D,
  /// VMware, VirGL, QXL) where OpenGL presentation may be accelerated but
  /// VA-API video decoding is typically unavailable.
  bool get isVirtualizedGpu {
    if (isSoftwareRenderer) return false;
    final renderer = glRenderer?.toLowerCase() ?? '';
    final vendor = glVendor?.toLowerCase() ?? '';
    return renderer.contains('svga3d') ||
        renderer.contains('virgl') ||
        renderer.contains('vmware') ||
        renderer.contains('virtualbox') ||
        renderer.contains('qxl') ||
        vendor.contains('vmware');
  }

  /// True when a non-software, non-virtualized renderer string was confirmed.
  bool get isConfirmedHardwareGpu {
    final renderer = glRenderer?.trim() ?? '';
    return renderer.isNotEmpty && !isSoftwareRenderer && !isVirtualizedGpu;
  }

  @override
  String toString() =>
      'LinuxGraphicsCapabilities('
      'backend=$displayBackend, renderer=$glRenderer, vendor=$glVendor, '
      'swEnv=$libglAlwaysSoftware, gallium=$galliumDriver, '
      'snap=$isSnap, appImage=$isAppImage, probeSucceeded=$probeSucceeded)';
}

/// Capability-driven MediaKit / libmpv video output and decoder configuration
/// for Linux.
@immutable
class LinuxMediaKitVideoStrategy {
  const LinuxMediaKitVideoStrategy({
    required this.enableHardwareAcceleration,
    required this.hwdec,
    required this.reason,
    this.gpuHwdecInterop,
  });

  /// Passed to `VideoControllerConfiguration.enableHardwareAcceleration`.
  ///
  /// When `false`, `media_kit_video` uses `MPV_RENDER_API_TYPE_SW` (`TextureSW`)
  /// and never passes `MPV_RENDER_PARAM_WL_DISPLAY` to `mpv_render_context_create`,
  /// completely avoiding the `libva-wayland.so.2.2000.0` `vaInitialize()` SIGSEGV
  /// under software-rendered Wayland.
  final bool enableHardwareAcceleration;

  /// Passed to `VideoControllerConfiguration.hwdec` (and libmpv `hwdec`).
  final String hwdec;

  /// Optional libmpv `gpu-hwdec-interop` override (e.g. `'no'` on virtualized
  /// GPUs so accelerated OpenGL presentation can run with software decoding
  /// without probing Wayland VA-API interop).
  final String? gpuHwdecInterop;

  /// Human-readable reason tag for diagnostics and logs.
  final String reason;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LinuxMediaKitVideoStrategy &&
          enableHardwareAcceleration == other.enableHardwareAcceleration &&
          hwdec == other.hwdec &&
          gpuHwdecInterop == other.gpuHwdecInterop &&
          reason == other.reason;

  @override
  int get hashCode =>
      Object.hash(enableHardwareAcceleration, hwdec, gpuHwdecInterop, reason);

  @override
  String toString() =>
      'LinuxMediaKitVideoStrategy('
      'enableHardwareAcceleration=$enableHardwareAcceleration, '
      'hwdec=$hwdec, gpuHwdecInterop=$gpuHwdecInterop, reason=$reason)';
}

/// Resolves the safest MediaKit video rendering and hardware-decoding strategy
/// for a Linux environment based on its probed [LinuxGraphicsCapabilities].
///
/// Design invariants:
/// - Confirmed software-only renderers (`llvmpipe`, `softpipe`, `swrast`,
///   `swiftshader`, `LIBGL_ALWAYS_SOFTWARE=1`): select software video output
///   (`MPV_RENDER_API_TYPE_SW`) and disable hardware decoder probing (`hwdec=no`)
///   so `media_kit_video` never invokes `MPV_RENDER_PARAM_WL_DISPLAY` /
///   `libva-wayland` `vaInitialize()`.
/// - Virtualized GPUs (e.g., VirtualBox `SVGA3D`): preserve accelerated OpenGL
///   presentation while disabling hardware decoder probing and VA-API interop
///   (`hwdec=no`, `gpu-hwdec-interop=no`).
/// - Confirmed physical GPUs: preserve hardware OpenGL presentation and use
///   `hwdec=auto-safe` (permitting clean software codec decoding with accelerated
///   presentation whenever VA-API is absent, without probing `v4l2m2m` copy
///   wrappers).
/// - Unconfirmed Wayland Snap/AppImage environments (where bundled
///   `libva-wayland.so.2.2000.0` can SIGSEGV if the host is software-rendered):
///   fail-safe to software rendering + `hwdec=no` rather than crashing natively.
LinuxMediaKitVideoStrategy resolveLinuxMediaKitVideoStrategy(
  LinuxGraphicsCapabilities caps,
) {
  if (caps.isSoftwareRenderer) {
    return const LinuxMediaKitVideoStrategy(
      enableHardwareAcceleration: false,
      hwdec: 'no',
      gpuHwdecInterop: 'no',
      reason: 'software_renderer_detected',
    );
  }

  if (caps.isVirtualizedGpu) {
    return const LinuxMediaKitVideoStrategy(
      enableHardwareAcceleration: true,
      hwdec: 'no',
      gpuHwdecInterop: 'no',
      reason: 'virtualized_gpu_software_decode',
    );
  }

  if (caps.isConfirmedHardwareGpu) {
    return const LinuxMediaKitVideoStrategy(
      enableHardwareAcceleration: true,
      hwdec: 'auto-safe',
      gpuHwdecInterop: null,
      reason: 'hardware_gpu_detected',
    );
  }

  // Probe unavailable or renderer string empty: guard bundled Wayland runtimes
  // (Snap mesa-2404 / AppImage bundled libva 1.20.0) against native SIGSEGV.
  if (caps.isWayland && (caps.isSnap || caps.isAppImage)) {
    return const LinuxMediaKitVideoStrategy(
      enableHardwareAcceleration: false,
      hwdec: 'no',
      gpuHwdecInterop: 'no',
      reason: 'unconfirmed_wayland_bundled_runtime_failsafe',
    );
  }

  return const LinuxMediaKitVideoStrategy(
    enableHardwareAcceleration: true,
    hwdec: 'auto-safe',
    gpuHwdecInterop: null,
    reason: 'default_auto_safe',
  );
}

/// Queries and caches Linux graphics capabilities via the native runner
/// MethodChannel (`com.ppplayer.app/linux_graphics`) with an environment-only
/// fallback for headless/test environments.
class LinuxGraphicsCapabilityProbe {
  LinuxGraphicsCapabilityProbe._();

  static const MethodChannel _channel = MethodChannel(
    'com.ppplayer.app/linux_graphics',
  );

  static LinuxGraphicsCapabilities? _cachedCapabilities;
  static LinuxMediaKitVideoStrategy? _cachedStrategy;
  static Future<LinuxMediaKitVideoStrategy>? _inFlight;

  /// Returns the cached strategy synchronously if [warmUp] has already run,
  /// otherwise computes a fast synchronous fallback from environment variables.
  static LinuxMediaKitVideoStrategy get currentStrategy {
    if (_cachedStrategy != null) return _cachedStrategy!;
    return resolveLinuxMediaKitVideoStrategy(fromEnvironmentOnly());
  }

  static LinuxGraphicsCapabilities? get cachedCapabilities =>
      _cachedCapabilities;

  /// Builds a conservative capability snapshot solely from process environment
  /// variables (no platform channel or native calls).
  static LinuxGraphicsCapabilities fromEnvironmentOnly([
    Map<String, String>? env,
  ]) {
    final e = env ?? (kIsWeb ? const <String, String>{} : Platform.environment);
    final sessionType = (e['XDG_SESSION_TYPE'] ?? '').trim().toLowerCase();
    final waylandDisplay = (e['WAYLAND_DISPLAY'] ?? '').trim();
    final x11Display = (e['DISPLAY'] ?? '').trim();
    final gdkBackend = (e['GDK_BACKEND'] ?? '').trim().toLowerCase();

    String backend = 'unknown';
    if (gdkBackend == 'x11') {
      backend = 'x11';
    } else if (gdkBackend == 'wayland' ||
        sessionType == 'wayland' ||
        waylandDisplay.isNotEmpty) {
      backend = 'wayland';
    } else if (sessionType == 'x11' || x11Display.isNotEmpty) {
      backend = 'x11';
    }

    final swFlag = (e['LIBGL_ALWAYS_SOFTWARE'] ?? '').trim().toLowerCase();
    final libglAlwaysSoftware =
        swFlag == '1' || swFlag == 'true' || swFlag == 'yes';

    return LinuxGraphicsCapabilities(
      displayBackend: backend,
      libglAlwaysSoftware: libglAlwaysSoftware,
      galliumDriver: e['GALLIUM_DRIVER'],
      isSnap: (e['SNAP'] ?? '').isNotEmpty,
      isAppImage: (e['APPIMAGE'] ?? '').isNotEmpty,
      probeSucceeded: false,
    );
  }

  /// Probes the Linux runner for OpenGL renderer & display backend once and
  /// caches the resolved [LinuxMediaKitVideoStrategy].
  ///
  /// Safe to call on non-Linux platforms (returns immediately without invoking
  /// any channel). Never throws.
  static Future<LinuxMediaKitVideoStrategy> warmUp({
    Duration timeout = const Duration(milliseconds: 800),
  }) {
    if (_cachedStrategy != null) return Future.value(_cachedStrategy!);
    if (kIsWeb || !Platform.isLinux) {
      const strategy = LinuxMediaKitVideoStrategy(
        enableHardwareAcceleration: true,
        hwdec: 'auto',
        reason: 'non_linux_default',
      );
      return Future.value(strategy);
    }
    return _inFlight ??= _probeInternal(timeout: timeout);
  }

  static Future<LinuxMediaKitVideoStrategy> _probeInternal({
    required Duration timeout,
  }) async {
    final envCaps = fromEnvironmentOnly();
    LinuxGraphicsCapabilities caps = envCaps;
    try {
      final raw = await _channel
          .invokeMapMethod<String, dynamic>('getGraphicsCapabilities')
          .timeout(timeout);
      if (raw != null) {
        caps = LinuxGraphicsCapabilities(
          displayBackend:
              (raw['displayBackend'] as String?)?.trim().isNotEmpty == true
                  ? (raw['displayBackend'] as String).trim()
                  : envCaps.displayBackend,
          glRenderer: (raw['glRenderer'] as String?)?.trim(),
          glVendor: (raw['glVendor'] as String?)?.trim(),
          libglAlwaysSoftware:
              (raw['libglAlwaysSoftware'] as bool?) ??
              envCaps.libglAlwaysSoftware,
          galliumDriver:
              (raw['galliumDriver'] as String?) ?? envCaps.galliumDriver,
          isSnap: envCaps.isSnap,
          isAppImage: envCaps.isAppImage,
          probeSucceeded: true,
        );
      }
    } catch (e) {
      debugPrint(
        'LinuxGraphicsCapabilityProbe: Native probe unavailable, '
        'using environment fallback ($e)',
      );
    }

    final strategy = resolveLinuxMediaKitVideoStrategy(caps);
    _cachedCapabilities = caps;
    _cachedStrategy = strategy;
    _inFlight = null;
    debugPrint('LinuxGraphicsCapabilityProbe: $caps -> $strategy');
    return strategy;
  }

  @visibleForTesting
  static void setOverrideForTesting(LinuxMediaKitVideoStrategy? strategy) {
    _cachedStrategy = strategy;
    _cachedCapabilities = null;
    _inFlight = null;
  }

  @visibleForTesting
  static void resetForTesting() {
    _cachedStrategy = null;
    _cachedCapabilities = null;
    _inFlight = null;
  }
}
