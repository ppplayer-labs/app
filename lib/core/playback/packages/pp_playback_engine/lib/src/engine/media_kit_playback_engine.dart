import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show WidgetsBinding;
import 'package:media_kit/media_kit.dart' hide Track;
import 'package:media_kit_video/media_kit_video.dart';

import '../models/playback_status.dart';
import '../models/playback_event.dart';
import '../models/playback_track.dart';
import 'playback_controller.dart';
import 'background_playback_experiment.dart';
import 'linux_video_capabilities.dart';

/// Authoritative snapshot of native player decoder and lifecycle state,
/// used to distinguish recoverable hardware-decoder probe warnings/errors
/// from genuine terminal playback failures.
@immutable
class NativePlaybackHealth {
  const NativePlaybackHealth({
    required this.isPlaying,
    required this.isBuffering,
    required this.eofReached,
    required this.idleActive,
    required this.hasSelectedAudioTrack,
    required this.hasSelectedVideoTrack,
    this.videoCodec,
    this.audioCodec,
    this.hwdecCurrent,
    this.position = Duration.zero,
    this.duration = Duration.zero,
  });

  final bool isPlaying;
  final bool isBuffering;
  final bool eofReached;
  final bool idleActive;
  final bool hasSelectedAudioTrack;
  final bool hasSelectedVideoTrack;
  final String? videoCodec;
  final String? audioCodec;
  final String? hwdecCurrent;
  final Duration position;
  final Duration duration;

  bool get hasActiveDecoder =>
      (videoCodec != null && videoCodec!.isNotEmpty) ||
      (audioCodec != null && audioCodec!.isNotEmpty);

  bool get hasSelectedMediaTrack =>
      hasSelectedAudioTrack || hasSelectedVideoTrack;

  /// True when the native player has active decoded/selected media and is not
  /// idle or terminated at EOF.
  bool get isHealthyForPlayback =>
      !idleActive &&
      !eofReached &&
      (hasActiveDecoder || hasSelectedMediaTrack || duration > Duration.zero);

  @override
  String toString() =>
      'NativePlaybackHealth(playing=$isPlaying, buffering=$isBuffering, '
      'eof=$eofReached, idle=$idleActive, vTrack=$hasSelectedVideoTrack, '
      'aTrack=$hasSelectedAudioTrack, vCodec=$videoCodec, aCodec=$audioCodec, '
      'hwdec=$hwdecCurrent, pos=$position, dur=$duration)';
}

/// Classification of an error string reported by MediaKit / libmpv.
enum MediaKitErrorClassification {
  /// Fatal failure that should transition to [PlaybackState.error] immediately
  /// (e.g. missing file, HTTP 403/404, corrupt/unrecognized container, no streams).
  immediatelyTerminal,

  /// Candidate hardware-decoder or codec-probe failure that libmpv may recover
  /// from via software decoding fallback (e.g. `h264_v4l2m2m`, Vulkan/CUDA
  /// probe errors, `[vd] Could not open codec.`). Must be confirmed against
  /// authoritative player health before failing playback.
  recoverableProbeCandidate,
}

/// Classifies raw MediaKit / libmpv error strings into terminal vs.
/// recoverable decoder-probe candidates and maps them to canonical error codes.
class MediaKitErrorClassifier {
  const MediaKitErrorClassifier._();

  static const List<String> _immediateTerminalMarkers = <String>[
    'no such file',
    'cannot open file',
    'failed to open',
    'permission denied',
    'access denied',
    'file_inaccessible',
    '403',
    'forbidden',
    '404',
    'not found',
    'timeout',
    'timed out',
    'unreachable',
    'connection refused',
    'no route',
    'tcp:',
    'no video or audio streams',
    'failed to recognize file format',
    'moov atom not found',
    'invalid data found',
    'corrupt',
    'error opening/initializing the selected',
    'failed initializing any suitable gpu context',
  ];

  static const List<String> _recoverableProbeMarkers = <String>[
    'could not open codec',
    'v4l2m2m',
    'could not find a valid device',
    "can't configure decoder",
    'vk_khr_video_decode_queue',
    'failed setup for format vulkan',
    'failed setup for format vaapi',
    'failed setup for format cuda',
    'failed setup for format vdpau',
    'failed setup for format drm_prime',
    'hwaccel initialisation returned error',
    'hwaccel initialization returned error',
    'cannot load libcuda',
    'could not dynamically load cuda',
    'avhwdevicecontext',
    'hardware decoding',
    'hwdec',
    'vaapi',
    'vdpau',
    'nvdec',
    'cuvid',
    'qsv',
    'no frame!',
  ];

  static MediaKitErrorClassification classify(String rawError) {
    final err = rawError.toLowerCase();
    for (final marker in _immediateTerminalMarkers) {
      if (err.contains(marker)) {
        return MediaKitErrorClassification.immediatelyTerminal;
      }
    }
    for (final marker in _recoverableProbeMarkers) {
      if (err.contains(marker)) {
        return MediaKitErrorClassification.recoverableProbeCandidate;
      }
    }
    return MediaKitErrorClassification.immediatelyTerminal;
  }

  static String mapErrorCode(String rawError) {
    final errStr = rawError.toLowerCase();
    if (errStr.contains('403') || errStr.contains('forbidden')) {
      return 'error:forbidden';
    }
    if (errStr.contains('access') ||
        errStr.contains('permission') ||
        errStr.contains('no such file') ||
        errStr.contains('cannot open file')) {
      return 'error:file_inaccessible';
    }
    if (errStr.contains('moov atom') ||
        errStr.contains('no video or audio streams') ||
        errStr.contains('failed to recognize file format') ||
        errStr.contains('invalid data') ||
        errStr.contains('corrupt')) {
      return 'error:unsupported_format';
    }
    if (errStr.contains('404') || errStr.contains('not found')) {
      return 'error:not_found';
    }
    if (errStr.contains('timeout') ||
        errStr.contains('timed out') ||
        errStr.contains('unreachable') ||
        errStr.contains('connection refused') ||
        errStr.contains('no route')) {
      return 'error:playback_timeout';
    }
    if (errStr.contains('format') || errStr.contains('codec')) {
      return 'error:unsupported_format';
    }
    return 'error:playback_failed';
  }
}

/// Returns an ISO-8601-like timestamp for diagnostic log lines.
String _ts() {
  final now = DateTime.now();
  return '${now.hour.toString().padLeft(2, '0')}:'
      '${now.minute.toString().padLeft(2, '0')}:'
      '${now.second.toString().padLeft(2, '0')}.'
      '${now.millisecond.toString().padLeft(3, '0')}';
}

/// Tagged diagnostic print — always present regardless of experiment flag.
void _diag(String msg) =>
    debugPrint('${_ts()} ${BackgroundPlaybackExperiment.tag} $msg');

// ---------------------------------------------------------------------------
// INativePlayerAdapter — injectable for production and tests
// ---------------------------------------------------------------------------

/// Abstraction over a single native media_kit player instance.
///
/// The production implementation ([MediaKitPlayerAdapter]) wraps the real
/// [Player]. Tests inject a fake that exposes the same event streams so the
/// engine's lifecycle logic can be exercised without a real media_kit player.
abstract class INativePlayerAdapter {
  Stream<bool> get playingStream;
  Stream<bool> get bufferingStream;
  Stream<Duration> get positionStream;
  Stream<Duration> get durationStream;
  Stream<Duration> get bufferStream;
  Stream<String> get errorStream;
  Stream<bool> get completedStream;
  Stream<VideoParams> get videoParamsStream;

  /// The [VideoController] associated with this player, or null for adapters
  /// that do not render video (e.g. audio-only test fakes).
  VideoController? get videoController;

  Future<void> open(
    String uri, {
    bool play = false,
    Map<String, String>? httpHeaders,
  });
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume100);
  Future<void> setRate(double rate);
  Future<void> setSubtitleTrack(SubtitleTrack track);
  Future<void> setSubtitleDelay(Duration delay);
  Future<void> setSubtitleAppearance({double? textSize, int? backgroundColor});

  bool get supportsTrackSelection;
  bool get supportsExternalSubtitles;
  bool get supportsSubtitleDelay;
  bool get supportsSubtitleTextSize;
  bool get supportsSubtitleBackgroundStyling;

  /// Queries authoritative decoder and lifecycle state from the underlying
  /// player, or returns null when unavailable (e.g. disposed or unsupported).
  Future<NativePlaybackHealth?> queryPlaybackHealth();

  /// Dispose this adapter and its underlying player. Must be idempotent.
  Future<void> dispose();
}

/// Production adapter wrapping a real [media_kit] [Player].
class MediaKitPlayerAdapter implements INativePlayerAdapter {
  static Player? _sharedPlayer;
  static VideoController? _sharedVideoController;
  static bool _linuxStrategyLogged = false;

  /// Unblocks `media_kit` calls when `VideoController` creation is parked on
  /// `WidgetsBinding.addPostFrameCallback` while the desktop window is
  /// minimized/hidden and vsync frames are suspended.
  @visibleForTesting
  static Future<void> unblockDetachedVideoControllerInit(
    PlatformPlayer? platform, {
    Duration timeout = const Duration(milliseconds: 250),
  }) async {
    if (platform == null ||
        !platform.isVideoControllerAttached ||
        platform.videoControllerCompleter.isCompleted) {
      return;
    }
    try {
      await platform.videoControllerCompleter.future.timeout(timeout);
    } on TimeoutException {
      if (!platform.videoControllerCompleter.isCompleted) {
        debugPrint(
          'MediaKitPlayerAdapter: VideoController init stalled off-screen; '
          'unblocking audio-first native playback.',
        );
        platform.isVideoControllerAttached = false;
      }
    }
  }

  MediaKitPlayerAdapter({bool needsVideoSurface = true}) {
    _sharedPlayer ??= Player(
      configuration: PlayerConfiguration(
        logLevel: kDebugMode ? MPVLogLevel.warn : MPVLogLevel.error,
      ),
    );
    _player = _sharedPlayer!;

    LinuxMediaKitVideoStrategy? linuxStrategy;
    if (!kIsWeb && Platform.isLinux) {
      linuxStrategy = LinuxGraphicsCapabilityProbe.currentStrategy;
      if (!_linuxStrategyLogged) {
        _linuxStrategyLogged = true;
        debugPrint(
          'MediaKitPlayerAdapter: Applying Linux video strategy: $linuxStrategy',
        );
      }
      try {
        if (linuxStrategy.gpuHwdecInterop != null) {
          (_player.platform as dynamic).setProperty(
            'gpu-hwdec-interop',
            linuxStrategy.gpuHwdecInterop!,
          );
        }
        (_player.platform as dynamic).setProperty('hwdec', linuxStrategy.hwdec);
      } catch (e) {
        debugPrint(
          'MediaKitPlayerAdapter: Failed to apply Linux hwdec/interop properties: $e',
        );
      }
    }

    if (needsVideoSurface) {
      if (_sharedVideoController == null) {
        _sharedVideoController =
            linuxStrategy != null
                ? VideoController(
                  _sharedPlayer!,
                  configuration: VideoControllerConfiguration(
                    enableHardwareAcceleration:
                        linuxStrategy.enableHardwareAcceleration,
                    hwdec: linuxStrategy.hwdec,
                  ),
                )
                : VideoController(_sharedPlayer!);
        try {
          WidgetsBinding.instance.ensureVisualUpdate();
        } catch (_) {}
      }
      _videoController = _sharedVideoController;
    }
    _logSubscription = _player.stream.log.listen((event) {
      if (kDebugMode) {
        debugPrint('MPV_LOG: ${event.level} - ${event.prefix}: ${event.text}');
      }
      // media_kit's player.stream.error only forwards `level == 'error'` and
      // omits `level == 'fatal'` (e.g. `fatal - cplayer: No video or audio
      // streams selected.` on corrupted containers). Forward fatal libmpv
      // messages so terminal media failures surface immediately instead of
      // waiting for the startup watchdog timeout.
      if (event.level == 'fatal' && !_fatalErrorController.isClosed) {
        _fatalErrorController.add('${event.prefix}: ${event.text}');
      }
    });
    _errorForwardSubscription = _player.stream.error.listen((err) {
      if (!_fatalErrorController.isClosed) {
        _fatalErrorController.add(err);
      }
    });
    try {
      // Enable ffmpeg HTTPS reconnects to prevent EOF/partial file when seeking
      (_player.platform as dynamic).setProperty(
        'stream-lavf-o',
        'reconnect=1,reconnect_streamed=1,reconnect_delay_max=5,reconnect_on_network_error=1,reconnect_on_http_error=5xx',
      );
      // Bounded default demuxer cache; open() tunes tighter limits for local files.
      (_player.platform as dynamic).setProperty('cache-secs', '60');
      (_player.platform as dynamic).setProperty(
        'demuxer-max-bytes',
        '48000000',
      ); // 48MB
      (_player.platform as dynamic).setProperty(
        'demuxer-max-back-bytes',
        '16000000',
      ); // 16MB
    } catch (e) {
      debugPrint('MediaKitPlaybackEngine: Failed to set mpv properties: $e');
    }
  }

  late final Player _player;
  VideoController? _videoController;
  StreamSubscription<PlayerLog>? _logSubscription;
  StreamSubscription<String>? _errorForwardSubscription;
  final _fatalErrorController = StreamController<String>.broadcast();
  bool _disposed = false;

  @override
  VideoController? get videoController => _videoController;

  @override
  Stream<bool> get playingStream => _player.stream.playing;
  @override
  Stream<bool> get bufferingStream => _player.stream.buffering;
  @override
  Stream<Duration> get positionStream => _player.stream.position;
  @override
  Stream<Duration> get durationStream => _player.stream.duration;
  @override
  Stream<Duration> get bufferStream => _player.stream.buffer;
  @override
  Stream<String> get errorStream => _fatalErrorController.stream;
  @override
  Stream<bool> get completedStream => _player.stream.completed;
  @override
  Stream<VideoParams> get videoParamsStream => _player.stream.videoParams;

  Media? _currentMedia;
  Future<void>? _cacheReady;

  Future<void> _configureCacheDirectory() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      // Android has no desktop home/cache directory for mpv's disk-cache default.
      final directory = await Directory(
        '${Directory.systemTemp.path}/ppplayer-mpv-cache',
      ).create(recursive: true);
      await (_player.platform as dynamic).setProperty(
        'demuxer-cache-dir',
        directory.path,
      );
    } on FileSystemException catch (error) {
      // An unavailable temporary directory must not prevent memory-cached playback.
      await (_player.platform as dynamic).setProperty('cache-on-disk', 'no');
      debugPrint('MediaKitPlaybackEngine: Disk cache unavailable: $error');
    }
  }

  @override
  Future<void> open(
    String uri, {
    bool play = false,
    Map<String, String>? httpHeaders,
  }) async {
    await unblockDetachedVideoControllerInit(_player.platform);
    await (_cacheReady ??= _configureCacheDirectory());
    final scheme =
        kIsWeb ? '' : (Uri.tryParse(uri)?.scheme.toLowerCase() ?? '');
    final local =
        !kIsWeb &&
        (scheme.isEmpty ||
            const {'asset', 'file', 'content'}.contains(scheme) ||
            RegExp(r'^[A-Za-z]:[\\/]').hasMatch(uri));
    if (!kIsWeb) {
      // Local files need precise seeks even when the target is between keyframes.
      // Keep keyframe seeking for network streams to avoid expensive HLS decoding.
      await (_player.platform as dynamic).setProperty(
        'hr-seek',
        local ? 'yes' : 'no',
      );
      // Local files read directly from disk and do not need large RAM demuxer caches.
      await (_player.platform as dynamic).setProperty(
        'cache-secs',
        local ? '20' : '60',
      );
      await (_player.platform as dynamic).setProperty(
        'demuxer-max-bytes',
        local ? '16000000' : '48000000',
      );
      await (_player.platform as dynamic).setProperty(
        'demuxer-max-back-bytes',
        local ? '4000000' : '16000000',
      );
    }
    // Bug fix: do NOT inject HTTP headers for local-scheme URIs (file://, content://,
    // asset://). libmpv ignores them for local sources, but on Android passing a header
    // map with a content:// URI can trigger an HTTP-resource code path and cause
    // access-denied failures.
    Map<String, String> headers;
    if (local) {
      headers = httpHeaders ?? const {};
    } else {
      headers = <String, String>{
        'User-Agent':
            'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36'
            ' (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
        'Accept': '*/*',
      };
      if (httpHeaders != null) {
        headers.addAll(httpHeaders);
      }
    }
    _currentMedia = Media(uri, httpHeaders: headers.isEmpty ? null : headers);
    return _player.open(_currentMedia!, play: play);
  }

  @override
  Future<void> play() => _player.play();
  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> stop() async {
    await unblockDetachedVideoControllerInit(_player.platform);
    return _player.stop();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);
  @override
  Future<void> setVolume(double volume100) => _player.setVolume(volume100);
  @override
  Future<void> setRate(double rate) => _player.setRate(rate);
  @override
  Future<void> setSubtitleTrack(SubtitleTrack track) =>
      _player.setSubtitleTrack(track);

  @override
  Future<void> setSubtitleDelay(Duration delay) async {
    if (_player.platform != null) {
      try {
        await (_player.platform as dynamic).setProperty(
          'sub-delay',
          (delay.inMilliseconds / 1000.0).toString(),
        );
      } catch (e) {
        debugPrint('Failed to set subtitle delay: $e');
      }
    }
  }

  @override
  Future<void> setSubtitleAppearance({
    double? textSize,
    int? backgroundColor,
  }) async {
    if (_player.platform != null) {
      try {
        if (textSize != null) {
          await (_player.platform as dynamic).setProperty(
            'sub-font-size',
            textSize.toString(),
          );
        }
        if (backgroundColor != null) {
          final hexColor =
              '#${backgroundColor.toRadixString(16).padLeft(8, '0')}';
          await (_player.platform as dynamic).setProperty(
            'sub-back-color',
            hexColor,
          );
        }
      } catch (e) {
        debugPrint('Failed to set subtitle appearance: $e');
      }
    }
  }

  @override
  bool get supportsTrackSelection => true;
  @override
  bool get supportsExternalSubtitles => true;
  @override
  bool get supportsSubtitleDelay => true;
  @override
  bool get supportsSubtitleTextSize => true;
  @override
  bool get supportsSubtitleBackgroundStyling => true;

  @override
  Future<NativePlaybackHealth?> queryPlaybackHealth() async {
    if (_disposed) return null;
    try {
      final state = _player.state;
      final selectedVideo = state.track.video;
      final selectedAudio = state.track.audio;
      final hasVideoTrack =
          selectedVideo.id != 'no' && selectedVideo.id != 'auto';
      final hasAudioTrack =
          selectedAudio.id != 'no' && selectedAudio.id != 'auto';

      String? videoCodec;
      String? audioCodec;
      String? hwdecCurrent;
      bool eofReached = state.completed;
      bool idleActive = false;

      final platform = _player.platform;
      if (!kIsWeb && platform != null) {
        Future<String?> readProp(String name) async {
          try {
            final value = await (platform as dynamic).getProperty(name);
            if (value == null) return null;
            final text = value.toString().trim();
            return text.isEmpty ? null : text;
          } catch (_) {
            return null;
          }
        }

        final results = await Future.wait<String?>([
          readProp('video-codec'),
          readProp('audio-codec-name'),
          readProp('hwdec-current'),
          readProp('eof-reached'),
          readProp('idle-active'),
        ]);
        videoCodec = results[0];
        audioCodec = results[1];
        hwdecCurrent = results[2];
        if (results[3] != null) {
          eofReached = results[3] == 'yes' || results[3] == 'true';
        }
        if (results[4] != null) {
          idleActive = results[4] == 'yes' || results[4] == 'true';
        }
      }

      return NativePlaybackHealth(
        isPlaying: state.playing,
        isBuffering: state.buffering,
        eofReached: eofReached,
        idleActive: idleActive,
        hasSelectedAudioTrack: hasAudioTrack,
        hasSelectedVideoTrack: hasVideoTrack,
        videoCodec: videoCodec,
        audioCodec: audioCodec,
        hwdecCurrent: hwdecCurrent,
        position: state.position,
        duration: state.duration,
      );
    } catch (e) {
      debugPrint('MediaKitPlayerAdapter: queryPlaybackHealth failed: $e');
      return null;
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _logSubscription?.cancel();
    _logSubscription = null;
    await _errorForwardSubscription?.cancel();
    _errorForwardSubscription = null;
    await _fatalErrorController.close();
    // We do NOT dispose the shared player to avoid native FFI crashes.
  }
}

// ---------------------------------------------------------------------------
// NativePlaybackSession — one per play/prepare attempt
// ---------------------------------------------------------------------------

/// Owns one native player instance and all its event subscriptions.
///
/// Event callbacks capture this object directly. When the engine replaces
/// [_activeSession] the old session reference no longer matches, so any
/// late-arriving event from the old player is trivially discarded without
/// inspecting URIs, extras, or readiness flags.
class NativePlaybackSession {
  NativePlaybackSession({
    required this.generation,
    required this.adapter,
    Duration startPosition = Duration.zero,
  }) : progressBaseline = startPosition;

  final int generation;
  final INativePlayerAdapter adapter;
  Duration progressBaseline;
  bool hasPlaybackProgress = false;
  bool hasValidVideoParams = false;
  bool hasValidDuration = false;
  String? pendingProbeErrorCode;
  Timer? probeConfirmationTimer;
  final List<StreamSubscription<dynamic>> subscriptions = [];
  bool _torn = false;

  VideoController? get videoController => adapter.videoController;

  void clearPendingProbeError() {
    probeConfirmationTimer?.cancel();
    probeConfirmationTimer = null;
    pendingProbeErrorCode = null;
  }

  /// Cancel subscriptions and dispose the adapter exactly once (idempotent).
  Future<void> tear() async {
    if (_torn) return;
    _torn = true;
    clearPendingProbeError();
    for (final sub in subscriptions) {
      sub.cancel();
    }
    subscriptions.clear();
    await adapter.dispose();
  }
}

// ---------------------------------------------------------------------------
// MediaKitPlaybackEngine
// ---------------------------------------------------------------------------

class MediaKitPlaybackEngine implements PlaybackController {
  /// Factory for native player adapters.
  ///
  /// Defaults to creating a [MediaKitPlayerAdapter] (production).
  /// Inject a controlled fake in tests to exercise the production engine's
  /// lifecycle logic without a real media_kit player.
  final INativePlayerAdapter Function()? nativeAdapterFactory;

  /// Bounded window used to confirm whether a candidate hardware-decoder probe
  /// error recovered via software decoding or represents a genuine failure.
  final Duration probeConfirmationTimeout;

  MediaKitPlaybackEngine({
    this.nativeAdapterFactory,
    this.probeConfirmationTimeout = const Duration(milliseconds: 900),
  }) {
    _initMediaKit();
  }

  void _initMediaKit() {
    try {
      MediaKit.ensureInitialized();
    } catch (e) {
      debugPrint(
        'MediaKitPlaybackEngine: MediaKit.ensureInitialized skipped (test env?): $e',
      );
    }
  }

  /// Informs the engine that the host activity is stopped (e.g. screen locked).
  /// Used to block IFrame playback dispatches when the WebView is frozen.
  static bool isActivityStopped = false;

  // ── Native session ─────────────────────────────────────────────────────────
  NativePlaybackSession? _activeSession;

  // ── Engine counters ────────────────────────────────────────────────────────
  int _playGeneration = 0;
  int _lastPlayedGeneration = 0;
  int _intentRevision = 0;
  bool _disposed = false;
  bool _attemptActive = false;
  Future<void>? _invalidationFuture;
  bool _recoveryUsed = false;
  bool _ready = false;
  int? _latePauseGeneration;
  int? _pauseIntentGeneration;
  bool _valid(int generation) =>
      !_disposed && _attemptActive && generation == _playGeneration;

  double? _currentStartSeconds;
  Duration? _confirmedPlaybackPosition;
  int _confirmedPositionGeneration = -1;

  Timer? _watchdogTimer;
  final _statusController = StreamController<PlaybackStatus>.broadcast();
  final _eventController = StreamController<PlaybackEvent>.broadcast();

  PlaybackStatus _currentStatus = const PlaybackStatus(supportsSpeed: true);
  PlaybackState? _intendedState;

  // ---------------------------------------------------------------------------
  // Session management
  // ---------------------------------------------------------------------------

  INativePlayerAdapter _makeAdapter({bool needsVideoSurface = true}) =>
      nativeAdapterFactory != null
          ? nativeAdapterFactory!()
          : MediaKitPlayerAdapter(needsVideoSurface: needsVideoSurface);

  /// Immediately detach [_activeSession] (so its callbacks are rejected), then
  /// stop + dispose it asynchronously. Must be called *before* any await so
  /// a superseded open() cannot race with cleanup.
  Future<void> _invalidateActiveSession() async {
    final old = _activeSession;
    _activeSession =
        null; // detach synchronously — callbacks rejected immediately

    if (old == null) {
      await _invalidationFuture;
      return;
    }

    Future<void> doInvalidate() async {
      try {
        await old.adapter.stop().timeout(const Duration(seconds: 1));
      } catch (_) {}
      await old.tear();
    }

    final previous = _invalidationFuture;
    final current =
        (previous == null)
            ? doInvalidate()
            : previous.whenComplete(doInvalidate);

    _invalidationFuture = current;
    // The production adapters share one native player. Finish each queued
    // teardown once before opening a replacement on that player.
    await current;
  }

  /// Bind session-owned adapter streams to engine update handlers.
  ///
  /// Each closure captures [session] by reference. If [session] is no longer
  /// [_activeSession] when the event fires the update is dropped with a single
  /// identity check — no URI comparison, no extras, no readiness flag.
  void _bindSession(NativePlaybackSession session) {
    final a = session.adapter;
    session.subscriptions.addAll([
      a.positionStream.listen((pos) {
        if (session != _activeSession || _disposed) return;
        // A playing acknowledgement can precede a failed native output.
        // Only position beyond the requested seek point proves playback started.
        if (_intendedState == PlaybackState.playing &&
            pos > session.progressBaseline) {
          session.hasPlaybackProgress = true;
          session.clearPendingProbeError();
          _watchdogTimer?.cancel();
        }
        _updateStatus(
          _currentStatus.copyWith(
            position: pos,
            isLive: _currentStatus.track?.liveStatus == PlaybackLiveStatus.live,
          ),
        );
      }),
      a.durationStream.listen((dur) {
        if (session != _activeSession || _disposed) return;
        if (dur > Duration.zero) {
          session.hasValidDuration = true;
          if (session.hasValidVideoParams) {
            session.clearPendingProbeError();
          }
        }
        final track = _currentStatus.track;
        bool isSeekable =
            dur > Duration.zero ||
            (track?.duration != null && track!.duration! > Duration.zero);
        // Conservatively disable seeking for explicitly live streams.
        if (track?.liveStatus == PlaybackLiveStatus.live) {
          isSeekable = false;
        }
        _updateStatus(
          _currentStatus.copyWith(
            duration: dur,
            isSeekable: isSeekable,
            isLive: track?.liveStatus == PlaybackLiveStatus.live,
          ),
        );
      }),
      a.bufferStream.listen((buf) {
        if (session != _activeSession || _disposed) return;
        _updateStatus(_currentStatus.copyWith(buffered: buf));
      }),
      a.playingStream.listen((playing) {
        if (session != _activeSession || _disposed) return;
        // Don't overwrite preparing — wait for buffering/playing stream events.
        if (_currentStatus.state == PlaybackState.preparing) return;
        _updateStatus(
          _currentStatus.copyWith(
            state: playing ? PlaybackState.playing : PlaybackState.paused,
          ),
        );
      }),
      a.errorStream.listen((err) {
        _handleNativeError(session, err);
      }),
      a.completedStream.listen((completed) {
        if (!completed) return;
        if (session != _activeSession || _disposed) return;
        session.clearPendingProbeError();
        _watchdogTimer?.cancel();
        _updateStatus(_currentStatus.copyWith(state: PlaybackState.ended));
      }),
      a.bufferingStream.listen((buffering) {
        if (session != _activeSession || _disposed) return;
        // Don't regress from a valid non-preparing state to "not-buffering"
        // unless we're already in buffering/playing.
        if (_currentStatus.state == PlaybackState.preparing && !buffering) {
          return;
        }
        _updateStatus(
          _currentStatus.copyWith(
            state:
                buffering
                    ? PlaybackState.buffering
                    : (_intendedState ?? PlaybackState.paused),
          ),
        );
      }),
      a.videoParamsStream.listen((params) {
        if (session != _activeSession || _disposed) return;
        final w = params.w ?? 0;
        final h = params.h ?? 0;
        final hasDimensions = w > 0 && h > 0;
        if (hasDimensions) {
          session.hasValidVideoParams = true;
          if (session.hasValidDuration ||
              _intendedState == PlaybackState.paused) {
            session.clearPendingProbeError();
          }
        }

        // If the track is statically known to be a video, don't let a transient 0x0
        // size param hide the view, which breaks native macOS texture binding.
        // Local audio with embedded cover art reports video dimensions too, so a
        // local track only shows video when it was classified isVideo at import.
        final hasVideo =
            (_currentStatus.track?.isVideo == true) ||
            (_currentStatus.track?.isLocal != true && hasDimensions);

        _updateStatus(
          _currentStatus.copyWith(
            hasVideo: hasVideo,
            activeVideoId: hasVideo ? _currentStatus.track?.id : null,
            videoAspectRatio: hasDimensions ? w / h : null,
          ),
        );
      }),
    ]);
  }

  void _handleNativeError(NativePlaybackSession session, String err) {
    debugPrint('MediaKitPlaybackEngine: [ERROR] $err');
    if (session != _activeSession || _disposed) return;

    final errorCode = MediaKitErrorClassifier.mapErrorCode(err);
    final classification = MediaKitErrorClassifier.classify(err);

    if (classification == MediaKitErrorClassification.immediatelyTerminal) {
      _failSessionError(session, errorCode);
      return;
    }

    // Recoverable hardware-decoder/codec-probe candidate:
    // If playback has already achieved real progress beyond its baseline, do
    // not abort an active stream on a late probe message.
    if (session.hasPlaybackProgress) {
      debugPrint(
        'MediaKitPlaybackEngine: Ignoring recoverable decoder-probe error '
        'after confirmed playback progress: $err',
      );
      return;
    }

    // Record the first pending error code and arm a single deterministic,
    // bounded confirmation timer. Repeated probe failures coalesce onto the
    // existing timer so a burst of probe errors never delays real failures.
    session.pendingProbeErrorCode ??= errorCode;
    if (session.probeConfirmationTimer == null) {
      debugPrint(
        'MediaKitPlaybackEngine: Deferring recoverable decoder-probe error '
        '($errorCode) for ${probeConfirmationTimeout.inMilliseconds}ms to '
        'confirm software fallback: $err',
      );
      session.probeConfirmationTimer = Timer(probeConfirmationTimeout, () {
        unawaited(_confirmPendingProbeError(session));
      });
    }
  }

  Future<void> _confirmPendingProbeError(NativePlaybackSession session) async {
    if (_disposed || session != _activeSession) return;
    session.probeConfirmationTimer = null;

    final pendingCode = session.pendingProbeErrorCode;
    if (pendingCode == null) return;

    if (session.hasPlaybackProgress) {
      session.clearPendingProbeError();
      return;
    }

    final health = await session.adapter.queryPlaybackHealth();
    if (_disposed || session != _activeSession) return;
    if (session.pendingProbeErrorCode == null || session.hasPlaybackProgress) {
      return;
    }

    final recoveredViaHealth =
        health != null &&
        health.isHealthyForPlayback &&
        (health.hasActiveDecoder ||
            session.hasValidVideoParams ||
            health.position > session.progressBaseline);
    final recoveredWhilePreparedPaused =
        _intendedState == PlaybackState.paused &&
        session.hasValidVideoParams &&
        session.hasValidDuration &&
        (health == null || (!health.idleActive && !health.eofReached));

    if (recoveredViaHealth || recoveredWhilePreparedPaused) {
      debugPrint(
        'MediaKitPlaybackEngine: Decoder-probe error recovered '
        '(health=$health, validVideo=${session.hasValidVideoParams}, '
        'validDuration=${session.hasValidDuration}). Continuing playback.',
      );
      session.clearPendingProbeError();
      return;
    }

    debugPrint(
      'MediaKitPlaybackEngine: Pending decoder-probe error did not recover '
      '(health=$health). Committing terminal error: $pendingCode',
    );
    _failSessionError(session, pendingCode);
  }

  void _failSessionError(NativePlaybackSession session, String errorCode) {
    if (_disposed || session != _activeSession) return;
    session.clearPendingProbeError();
    _watchdogTimer?.cancel();
    _updateStatus(
      _currentStatus.copyWith(state: PlaybackState.error, error: errorCode),
    );
  }

  // ---------------------------------------------------------------------------
  // PlaybackController interface
  // ---------------------------------------------------------------------------

  @override
  Stream<PlaybackStatus> get statusStream => _statusController.stream;

  @override
  Stream<PlaybackEvent> get eventStream => _eventController.stream;

  @override
  PlaybackStatus get currentStatus => _currentStatus;

  /// Returns the [VideoController] for the currently active native session,
  /// or null when no native session is active (idle, IFrame mode, or disposed).
  @override
  dynamic get renderer => _activeSession?.videoController;
  // ---------------------------------------------------------------------------
  // prepare()
  // ---------------------------------------------------------------------------

  @override
  Future<void> prepare(PlaybackTrack track, {Duration? position}) async {
    if (_disposed) return;

    if (track.isLocal || track.sourceType == PlaybackSourceType.networkStream) {
      final uri = track.isLocal ? track.localMediaUri : track.networkMediaUri;
      if (uri == null) {
        _updateStatus(
          _currentStatus.copyWith(
            track: track,
            state: PlaybackState.error,
            error: 'Media URI is missing for ${track.id}',
          ),
        );
        return;
      }

      // ── Invalidate immediately BEFORE any await ───────────────────────────
      _intentRevision++;
      _intendedState = PlaybackState.paused;
      _playGeneration++;
      final myGen = _playGeneration;

      await _invalidateActiveSession();
      if (_disposed || _playGeneration != myGen) return;

      // ── Create and activate the new session ───────────────────────────────
      final needsVideoSurface =
          track.isVideo || track.sourceType == PlaybackSourceType.networkStream;
      final session = NativePlaybackSession(
        generation: myGen,
        adapter: _makeAdapter(needsVideoSurface: needsVideoSurface),
      );
      // Assign _activeSession first so its callbacks are accepted and the
      // renderer getter immediately returns the new VideoController.
      _activeSession = session;
      _attemptActive = true;
      _recoveryUsed = false;
      _ready = false;
      _latePauseGeneration = null;

      // Bind callbacks BEFORE opening so initialization events during open()
      // are accepted.
      _bindSession(session);

      // Arm watchdog to prevent hanging on inaccessible files or broken streams
      _watchdogTimer?.cancel();
      _watchdogTimer = Timer(Duration(seconds: track.isLocal ? 5 : 20), () {
        if (_disposed || _activeSession != session) return;
        if (_currentStatus.state == PlaybackState.preparing ||
            _currentStatus.state == PlaybackState.buffering) {
          _failAttempt(
            myGen,
            track.isLocal
                ? 'error:file_inaccessible'
                : 'error:playback_timeout',
          );
        }
      });

      // Publish the new renderer and status BEFORE opening media.
      _updateStatus(
        _currentStatus.copyWith(
          track: track,
          state: PlaybackState.preparing,
          clearError: true,
          activeVideoId: track.isVideo ? track.id : null,
          hasVideo: track.isVideo,
          isIFrameMode: false,
          generation: myGen,
          isLive: track.liveStatus == PlaybackLiveStatus.live,
          isSeekable: false,
          position: Duration.zero,
          duration: Duration.zero,
          buffered: Duration.zero,
        ),
      );

      try {
        // Non-autoplay: open without starting playback.
        await session.adapter
            .open(uri, play: false, httpHeaders: track.httpHeaders)
            .timeout(const Duration(seconds: 10));
        if (_disposed || _activeSession != session) return;

        // Apply settings AFTER open() to avoid hanging media_kit on Android.
        await session.adapter.setVolume(_currentStatus.volume * 100);
        if (_disposed || _activeSession != session) return;
        await session.adapter.setRate(_currentStatus.speed);
        if (_disposed || _activeSession != session) return;

        if (position != null) {
          await session.adapter.seek(position);
          if (_disposed || _activeSession != session) return;
        }

        // Do not overwrite a terminal state (error/ended) that may have arrived
        // from a stream event during open().
        if (_currentStatus.state == PlaybackState.preparing) {
          _updateStatus(_currentStatus.copyWith(state: PlaybackState.paused));
        }
      } catch (e) {
        if (_disposed || _activeSession != session) return;
        _failSessionError(
          session,
          MediaKitErrorClassifier.mapErrorCode(e.toString()),
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // play()
  // ---------------------------------------------------------------------------

  @override
  Future<void> play(
    PlaybackTrack track, {
    Duration startAt = Duration.zero,
    bool play = true,
  }) async {
    if (_disposed) return;

    if (track.isLocal || track.sourceType == PlaybackSourceType.networkStream) {
      final uri = track.isLocal ? track.localMediaUri : track.networkMediaUri;
      if (uri == null) {
        _updateStatus(
          _currentStatus.copyWith(
            track: track,
            state: PlaybackState.error,
            error: 'Media URI is missing for ${track.id}',
          ),
        );
        return;
      }

      // ── Invalidate immediately BEFORE any await ───────────────────────────
      _attemptActive = false;
      _intentRevision++;
      _intendedState = play ? PlaybackState.playing : PlaybackState.paused;
      _playGeneration++;
      final myGen = _playGeneration;
      _watchdogTimer?.cancel();

      await _invalidateActiveSession();
      if (_disposed || _playGeneration != myGen) return;

      // ── Create and activate the new session ───────────────────────────────
      final needsVideoSurface =
          track.isVideo || track.sourceType == PlaybackSourceType.networkStream;
      final session = NativePlaybackSession(
        generation: myGen,
        adapter: _makeAdapter(needsVideoSurface: needsVideoSurface),
        startPosition: startAt,
      );
      _activeSession = session;
      _attemptActive = true;
      _recoveryUsed = false;
      _ready = false;
      _latePauseGeneration = null;

      // Bind callbacks BEFORE opening so initialization events during open()
      // are accepted.
      _bindSession(session);

      // Arm watchdog to prevent hanging on inaccessible files or broken streams
      _watchdogTimer?.cancel();
      _watchdogTimer = Timer(Duration(seconds: track.isLocal ? 5 : 20), () {
        if (_disposed || _activeSession != session) return;
        final stalledStart =
            _currentStatus.state == PlaybackState.playing &&
            _intendedState == PlaybackState.playing &&
            !session.hasPlaybackProgress;
        if (stalledStart ||
            _currentStatus.state == PlaybackState.preparing ||
            _currentStatus.state == PlaybackState.buffering) {
          _failAttempt(
            myGen,
            track.isLocal && !stalledStart
                ? 'error:file_inaccessible'
                : 'error:playback_timeout',
          );
        }
      });

      // Publish the new renderer and status BEFORE opening media.
      _updateStatus(
        _currentStatus.copyWith(
          track: track,
          state: PlaybackState.preparing,
          clearError: true,
          activeVideoId: track.isVideo ? track.id : null,
          hasVideo: track.isVideo,
          isIFrameMode: false,
          generation: myGen,
          isLive: track.liveStatus == PlaybackLiveStatus.live,
          isSeekable: false,
          position: Duration.zero,
          duration: Duration.zero,
          buffered: Duration.zero,
        ),
      );

      try {
        // Non-autoplay open: explicitly start after verifying session ownership.
        await session.adapter
            .open(uri, play: false, httpHeaders: track.httpHeaders)
            .timeout(const Duration(seconds: 10));
        if (_disposed || _activeSession != session) return;

        // Apply user settings AFTER open() to prevent Android deadlocks.
        // Bug fix: guard each async call so a concurrent stop()/play() that
        // replaces _activeSession does not apply settings to a stale player.
        await session.adapter.setVolume(_currentStatus.volume * 100);
        if (_disposed || _activeSession != session) return;
        await session.adapter.setRate(_currentStatus.speed);
        if (_disposed || _activeSession != session) return;

        if (startAt > Duration.zero) {
          await session.adapter.seek(startAt);
          if (_disposed || _activeSession != session) return;
        }

        if (_intendedState == PlaybackState.playing) {
          await session.adapter.play();
          if (_disposed || _activeSession != session) return;
        }

        // Reconcile: move out of preparing if no terminal state arrived yet.
        final terminalStates = {PlaybackState.error, PlaybackState.ended};
        if (!terminalStates.contains(_currentStatus.state) &&
            _currentStatus.state == PlaybackState.preparing) {
          _updateStatus(
            _currentStatus.copyWith(state: PlaybackState.buffering),
          );
        }
      } catch (e) {
        if (_disposed || _activeSession != session) return;
        if (_valid(myGen)) {
          _failAttempt(
            myGen,
            MediaKitErrorClassifier.mapErrorCode(e.toString()),
          );
        }
      }
    }
  }

  @override
  Future<void> pause({
    String caller = 'user',
    bool failOnTimeout = false,
  }) async {
    if (_disposed) return;
    if (_currentStatus.state == PlaybackState.paused ||
        _currentStatus.state == PlaybackState.idle) {
      return;
    }
    _intendedState = PlaybackState.paused;
    _updateStatus(_currentStatus.copyWith(state: PlaybackState.paused));
    await _activeSession?.adapter.pause();
  }

  @override
  Future<void> resume() async {
    _intentRevision++;
    if (BackgroundPlaybackExperiment.enabled &&
        _currentStatus.isIFrameMode &&
        isActivityStopped) {
      _diag(
        'ENGINE resume() PASS-THROUGH [EXPERIMENT]: activity stopped but guard disabled.',
      );
    }

    _intendedState = PlaybackState.playing;
    await _activeSession?.adapter.play();
  }

  @override
  Future<void> stop() async {
    _playGeneration++;
    _intentRevision++;
    _attemptActive = false;
    _watchdogTimer?.cancel();
    _intendedState = PlaybackState.paused;

    // Optimistically update before awaiting so the UI reflects idle immediately.
    _updateStatus(
      _currentStatus.copyWith(
        state: PlaybackState.idle,
        track: null,
        activeVideoId: null,
      ),
    );

    await _invalidateActiveSession();
  }

  @override
  Future<void> seekTo(Duration position) async {
    if (!_currentStatus.isSeekable) {
      debugPrint(
        'MediaKitPlaybackEngine: Blocked seek attempt to $position '
        '(isSeekable=false). Network capability is unknown or stream is live.',
      );
      return;
    }

    final wasPlaying = _currentStatus.state == PlaybackState.playing;

    final session = _activeSession;
    if (session == null) return;
    // A seek acknowledgement is not playback progress. Move the baseline
    // before dispatch so a backward seek during startup can still advance.
    session.progressBaseline = position;
    await session.adapter.seek(position);
    if (wasPlaying && _activeSession == session) {
      await session.adapter.play();
    }
  }

  @override
  Future<void> setVolume(double volume) async {
    await _activeSession?.adapter.setVolume(volume * 100);
    _updateStatus(_currentStatus.copyWith(volume: volume));
  }

  @override
  bool get supportsSpeed => true;

  /// True only when MediaKit is rendering the video surface (not YouTube iframe).
  @override
  bool get supportsVideoFitMode =>
      _currentStatus.hasVideo && !_currentStatus.isIFrameMode;

  @override
  Future<void> setSpeed(double speed) async {
    await _activeSession?.adapter.setRate(speed);
  }

  @override
  Future<void> setSubtitleTrack(String? uri) async {
    if (uri == null) {
      await _activeSession?.adapter.setSubtitleTrack(SubtitleTrack.no());
    } else {
      await _activeSession?.adapter.setSubtitleTrack(SubtitleTrack.uri(uri));
    }
  }

  @override
  bool get supportsTrackSelection =>
      _activeSession?.adapter.supportsTrackSelection ?? false;

  @override
  bool get supportsExternalSubtitles =>
      _activeSession?.adapter.supportsExternalSubtitles ?? false;

  @override
  bool get supportsSubtitleDelay =>
      _activeSession?.adapter.supportsSubtitleDelay ?? false;

  @override
  bool get supportsSubtitleTextSize =>
      _activeSession?.adapter.supportsSubtitleTextSize ?? false;

  @override
  bool get supportsSubtitleBackgroundStyling =>
      _activeSession?.adapter.supportsSubtitleBackgroundStyling ?? false;

  @override
  Future<void> setSubtitleDelay(Duration delay) async {
    await _activeSession?.adapter.setSubtitleDelay(delay);
  }

  @override
  Future<void> setSubtitleAppearance({
    double? textSize,
    int? backgroundColor,
  }) async {
    await _activeSession?.adapter.setSubtitleAppearance(
      textSize: textSize,
      backgroundColor: backgroundColor,
    );
  }
  // ---------------------------------------------------------------------------
  // Status update + IFrame position polling
  // ---------------------------------------------------------------------------

  void _failAttempt(int generation, String error) {
    if (!_valid(generation)) return;
    _attemptActive = false;
    _activeSession?.clearPendingProbeError();
    _watchdogTimer?.cancel();
    _updateStatus(
      _currentStatus.copyWith(state: PlaybackState.error, error: error),
    );
  }

  void _updateStatus(PlaybackStatus status) {
    if (_disposed) return;
    if (status.state != _currentStatus.state) {
      _diag(
        'STATE ${_currentStatus.state} → ${status.state} '
        'gen=$_playGeneration intended=$_intendedState '
        'activityStopped=$isActivityStopped',
      );
    }
    _currentStatus = status.copyWith(generation: _playGeneration);
    _statusController.add(_currentStatus);
  }

  // ---------------------------------------------------------------------------
  // dispose
  // ---------------------------------------------------------------------------

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _attemptActive = false;
    _playGeneration++;
    _watchdogTimer?.cancel();

    // Detach and cancel the active session's subscriptions synchronously;
    // adapter disposal is awaited to ensure native resources are freed.
    // Subscriptions must be cancelled BEFORE the native object is freed to
    // prevent a callback firing into a freed object (SIGABRT in libmpv).
    final session = _activeSession;
    _activeSession = null;
    if (session != null) {
      session.clearPendingProbeError();
      for (final sub in session.subscriptions) {
        sub.cancel();
      }
      session.subscriptions.clear();
      try {
        await session.adapter.dispose().timeout(const Duration(seconds: 2));
      } catch (e) {
        // Native cleanup failed or timed out, but Dart state is isolated.
      }
    }
    _statusController.close();
    _eventController.close();
  }
}
