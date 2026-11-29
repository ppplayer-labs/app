import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' show SubtitleTrack, VideoParams;
import 'package:media_kit_video/media_kit_video.dart' show VideoController;
import 'package:pp_playback_engine/pp_playback_engine.dart';

class _ControlledNativeAdapter implements INativePlayerAdapter {
  final _playingCtrl = StreamController<bool>.broadcast();
  final _bufferingCtrl = StreamController<bool>.broadcast();
  final _positionCtrl = StreamController<Duration>.broadcast();
  final _durationCtrl = StreamController<Duration>.broadcast();
  final _bufferCtrl = StreamController<Duration>.broadcast();
  final _errorCtrl = StreamController<String>.broadcast();
  final _completedCtrl = StreamController<bool>.broadcast();
  final _videoParamsCtrl = StreamController<VideoParams>.broadcast();

  bool _disposed = false;
  bool closeStreamsOnDispose = true;
  int healthQueryCount = 0;
  NativePlaybackHealth? Function()? healthProvider;

  void emitPlaying(bool v) {
    if (!_playingCtrl.isClosed) _playingCtrl.add(v);
  }

  void emitBuffering(bool v) {
    if (!_bufferingCtrl.isClosed) _bufferingCtrl.add(v);
  }

  void emitPosition(Duration d) {
    if (!_positionCtrl.isClosed) _positionCtrl.add(d);
  }

  void emitDuration(Duration d) {
    if (!_durationCtrl.isClosed) _durationCtrl.add(d);
  }

  void emitError(String err) {
    if (!_errorCtrl.isClosed) _errorCtrl.add(err);
  }

  void emitVideoParams(VideoParams params) {
    if (!_videoParamsCtrl.isClosed) _videoParamsCtrl.add(params);
  }

  @override
  VideoController? get videoController => null;
  @override
  Stream<bool> get playingStream => _playingCtrl.stream;
  @override
  Stream<bool> get bufferingStream => _bufferingCtrl.stream;
  @override
  Stream<Duration> get positionStream => _positionCtrl.stream;
  @override
  Stream<Duration> get durationStream => _durationCtrl.stream;
  @override
  Stream<Duration> get bufferStream => _bufferCtrl.stream;
  @override
  Stream<String> get errorStream => _errorCtrl.stream;
  @override
  Stream<bool> get completedStream => _completedCtrl.stream;
  @override
  Stream<VideoParams> get videoParamsStream => _videoParamsCtrl.stream;

  @override
  Future<void> open(
    String uri, {
    bool play = false,
    Map<String, String>? httpHeaders,
  }) async {
    if (!_disposed) _bufferingCtrl.add(true);
  }

  @override
  Future<void> play() async {
    if (!_disposed) _playingCtrl.add(true);
  }

  @override
  Future<void> pause() async {
    if (!_disposed) _playingCtrl.add(false);
  }

  @override
  Future<void> stop() async {
    if (!_disposed) _playingCtrl.add(false);
  }

  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setVolume(double volume100) async {}
  @override
  Future<void> setRate(double rate) async {}
  @override
  Future<void> setSubtitleTrack(SubtitleTrack track) async {}
  @override
  Future<void> setSubtitleDelay(Duration delay) async {}
  @override
  Future<void> setSubtitleAppearance({
    double? textSize,
    int? backgroundColor,
  }) async {}
  @override
  bool get supportsTrackSelection => false;
  @override
  bool get supportsExternalSubtitles => false;
  @override
  bool get supportsSubtitleDelay => false;
  @override
  bool get supportsSubtitleTextSize => false;
  @override
  bool get supportsSubtitleBackgroundStyling => false;

  @override
  Future<NativePlaybackHealth?> queryPlaybackHealth() async {
    healthQueryCount++;
    return healthProvider?.call();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    if (closeStreamsOnDispose) {
      await _playingCtrl.close();
      await _bufferingCtrl.close();
      await _positionCtrl.close();
      await _durationCtrl.close();
      await _bufferCtrl.close();
      await _errorCtrl.close();
      await _completedCtrl.close();
      await _videoParamsCtrl.close();
    }
  }
}

void main() {
  const mp4Track = PlaybackTrack(
    id: 'local-h264',
    title: 'test_h264_aac.mp4',
    localMediaUri: 'file:///home/vboxuser/PPPlayer-QA/media/test_h264_aac.mp4',
    sourceType: PlaybackSourceType.local,
    isVideo: true,
  );
  const wavTrack = PlaybackTrack(
    id: 'local-wav',
    title: 'test_audio_60s.wav',
    localMediaUri: 'file:///home/vboxuser/PPPlayer-QA/media/test_audio_60s.wav',
    sourceType: PlaybackSourceType.local,
  );
  const corruptTrack = PlaybackTrack(
    id: 'local-corrupt',
    title: 'test_corrupted.mp4',
    localMediaUri: 'file:///home/vboxuser/PPPlayer-QA/media/test_corrupted.mp4',
    sourceType: PlaybackSourceType.local,
    isVideo: true,
  );

  group('Phase 1: MediaKit codec-probe recovery vs terminal failures', () {
    late List<_ControlledNativeAdapter> adapters;
    late MediaKitPlaybackEngine engine;
    late List<PlaybackStatus> statuses;
    late StreamSubscription<PlaybackStatus> sub;

    setUp(() {
      adapters = [];
      engine = MediaKitPlaybackEngine(
        probeConfirmationTimeout: const Duration(milliseconds: 500),
        nativeAdapterFactory: () {
          final a = _ControlledNativeAdapter();
          adapters.add(a);
          return a;
        },
      );
      statuses = [];
      sub = engine.statusStream.listen(statuses.add);
    });

    tearDown(() async {
      await engine.dispose();
      await sub.cancel();
    });

    testWidgets(
      '1. Recoverable H.264 v4l2m2m hardware decoder failure does not abort playback',
      (tester) async {
        await engine.play(mp4Track);
        final a = adapters.single;

        a.emitError('h264_v4l2m2m: Could not find a valid device');
        a.emitError("h264_v4l2m2m: can't configure decoder");
        a.emitError('Could not open codec.');
        await tester.pump(const Duration(milliseconds: 100));

        // Software fallback opens video and advances playback.
        a.emitDuration(const Duration(seconds: 20));
        a.emitVideoParams(VideoParams(w: 1280, h: 720));
        a.emitBuffering(false);
        a.emitPosition(const Duration(milliseconds: 500));
        await tester.pump(const Duration(seconds: 2));

        expect(engine.currentStatus.state, PlaybackState.playing);
        expect(engine.currentStatus.error, isNull);
        expect(statuses.where((s) => s.state == PlaybackState.error), isEmpty);
      },
    );

    testWidgets(
      '2. Recovery confirmed via authoritative software-decoding health snapshot',
      (tester) async {
        await engine.play(mp4Track);
        final a = adapters.single;
        a.healthProvider =
            () => const NativePlaybackHealth(
              isPlaying: true,
              isBuffering: false,
              eofReached: false,
              idleActive: false,
              hasSelectedAudioTrack: true,
              hasSelectedVideoTrack: true,
              videoCodec: 'H.264 / AVC / MPEG-4 AVC / MPEG-4 part 10',
              audioCodec: 'aac',
              hwdecCurrent: 'no',
              position: Duration(milliseconds: 250),
              duration: Duration(seconds: 20),
            );

        a.emitError('Could not open codec.');
        await tester.pump(const Duration(milliseconds: 600));

        expect(a.healthQueryCount, 1);
        expect(engine.currentStatus.state, PlaybackState.playing);
        expect(engine.currentStatus.error, isNull);
        // Confirm progress arrives before startup watchdog expires.
        a.emitPosition(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 6));
        expect(engine.currentStatus.state, PlaybackState.playing);
      },
    );

    testWidgets(
      '3. Recoverable Vulkan hardware-decoder probe error recovers cleanly',
      (tester) async {
        await engine.play(mp4Track);
        final a = adapters.single;

        a.emitError(
          'h264: Device does not support the VK_KHR_video_decode_queue extension!',
        );
        a.emitError(
          'h264: Failed setup for format vulkan: hwaccel initialisation returned error.',
        );
        a.emitError('h264: no frame!');
        await tester.pump(const Duration(milliseconds: 100));

        a.emitDuration(const Duration(seconds: 20));
        a.emitVideoParams(VideoParams(w: 1280, h: 720));
        a.emitPosition(const Duration(milliseconds: 300));
        await tester.pump(const Duration(seconds: 2));

        expect(engine.currentStatus.state, PlaybackState.playing);
        expect(engine.currentStatus.error, isNull);
      },
    );

    testWidgets('4. Recoverable CUDA probe failure recovers cleanly', (
      tester,
    ) async {
      await engine.play(mp4Track);
      final a = adapters.single;

      a.emitError('CUDA: Cannot load libcuda.so.1');
      a.emitError('CUDA: Could not dynamically load CUDA');
      await tester.pump(const Duration(milliseconds: 100));

      a.emitDuration(const Duration(seconds: 20));
      a.emitPosition(const Duration(milliseconds: 400));
      await tester.pump(const Duration(seconds: 2));

      expect(engine.currentStatus.state, PlaybackState.playing);
      expect(engine.currentStatus.error, isNull);
    });

    testWidgets(
      '5. Multiple recoverable errors coalesce onto a single bounded confirmation window',
      (tester) async {
        await engine.play(mp4Track);
        final a = adapters.single;
        a.healthProvider =
            () => const NativePlaybackHealth(
              isPlaying: false,
              isBuffering: false,
              eofReached: true,
              idleActive: true,
              hasSelectedAudioTrack: false,
              hasSelectedVideoTrack: false,
            );

        a.emitError('CUDA: Cannot load libcuda.so.1');
        await tester.pump(const Duration(milliseconds: 200));
        a.emitError('h264_v4l2m2m: Could not find a valid device');
        await tester.pump(const Duration(milliseconds: 200));
        a.emitError('Could not open codec.');
        // Total elapsed = 400ms; timer was armed at t=0 for 500ms, so 150ms
        // later (t=550ms) it must fire rather than having been reset.
        await tester.pump(const Duration(milliseconds: 150));

        expect(engine.currentStatus.state, PlaybackState.error);
        expect(engine.currentStatus.error, 'error:playback_failed');
      },
    );

    testWidgets(
      '6. Genuine unsupported codec (no fallback decoder/progress) reports terminal error',
      (tester) async {
        await engine.play(mp4Track);
        final a = adapters.single;
        a.healthProvider =
            () => const NativePlaybackHealth(
              isPlaying: false,
              isBuffering: false,
              eofReached: false,
              idleActive: true,
              hasSelectedAudioTrack: false,
              hasSelectedVideoTrack: false,
              videoCodec: null,
              audioCodec: null,
            );

        a.emitError('Could not open codec.');
        await tester.pump(const Duration(milliseconds: 200));
        // Still waiting within bounded confirmation window.
        expect(engine.currentStatus.state, isNot(PlaybackState.error));

        await tester.pump(const Duration(milliseconds: 400));
        expect(engine.currentStatus.state, PlaybackState.error);
        expect(engine.currentStatus.error, 'error:unsupported_format');
      },
    );

    testWidgets('7. Corrupted MP4 fails immediately as unsupported_format', (
      tester,
    ) async {
      await engine.play(corruptTrack);
      final a = adapters.single;

      a.emitError('No video or audio streams selected.');
      await tester.pump();

      expect(engine.currentStatus.state, PlaybackState.error);
      expect(engine.currentStatus.error, 'error:unsupported_format');
    });

    testWidgets(
      '7b. Corrupted MP4 with moov atom not found maps to unsupported_format immediately',
      (tester) async {
        await engine.play(corruptTrack);
        final a = adapters.single;

        a.emitError('moov atom not found');
        await tester.pump();

        expect(engine.currentStatus.state, PlaybackState.error);
        expect(engine.currentStatus.error, 'error:unsupported_format');
      },
    );

    testWidgets(
      '8. Missing media file fails immediately as file_inaccessible',
      (tester) async {
        await engine.play(mp4Track);
        final a = adapters.single;

        a.emitError(
          "Cannot open file '/missing.mp4': No such file or directory",
        );
        await tester.pump();

        expect(engine.currentStatus.state, PlaybackState.error);
        expect(engine.currentStatus.error, 'error:file_inaccessible');
      },
    );

    testWidgets(
      '9. Track switching during pending recovery cancels old timer and protects new track',
      (tester) async {
        await engine.play(mp4Track);
        final first = adapters.last;
        first.healthProvider =
            () => const NativePlaybackHealth(
              isPlaying: false,
              isBuffering: false,
              eofReached: true,
              idleActive: true,
              hasSelectedAudioTrack: false,
              hasSelectedVideoTrack: false,
            );

        first.emitError('Could not open codec.');
        await tester.pump(const Duration(milliseconds: 200));

        // User switches to WAV track before Track 1's confirmation timer fires.
        await engine.play(wavTrack);
        final second = adapters.last;
        second.emitDuration(const Duration(seconds: 60));
        second.emitPosition(const Duration(seconds: 1));
        await tester.pump(const Duration(seconds: 2));

        expect(first.healthQueryCount, 0);
        expect(engine.currentStatus.track?.id, wavTrack.id);
        expect(engine.currentStatus.state, PlaybackState.playing);
        expect(engine.currentStatus.error, isNull);
      },
    );

    testWidgets(
      '10. Disposal while recovery confirmation is pending cancels cleanly',
      (tester) async {
        await engine.play(mp4Track);
        final a = adapters.single;
        a.emitError('Could not open codec.');
        await tester.pump(const Duration(milliseconds: 150));

        await engine.dispose();
        await tester.pump(const Duration(seconds: 2));

        expect(a.healthQueryCount, 0);
        expect(statuses.where((s) => s.state == PlaybackState.error), isEmpty);
      },
    );

    testWidgets(
      '11. Stale error event from old adapter never mutates new track state',
      (tester) async {
        await engine.play(mp4Track);
        final first = adapters.last;
        first.closeStreamsOnDispose = false;

        await engine.play(wavTrack);
        final second = adapters.last;
        second.emitDuration(const Duration(seconds: 60));
        second.emitPosition(const Duration(seconds: 1));
        await tester.pump();

        // Late terminal and probe errors arrive from the previous adapter.
        first.emitError('No video or audio streams selected.');
        first.emitError('Could not open codec.');
        await tester.pump(const Duration(seconds: 2));

        expect(engine.currentStatus.track?.id, wavTrack.id);
        expect(engine.currentStatus.state, PlaybackState.playing);
        expect(engine.currentStatus.error, isNull);
        await first.dispose();
      },
    );

    testWidgets(
      '12. No unintended auto-skip signal emitted after successful software fallback',
      (tester) async {
        final errorEmissions = <PlaybackStatus>[];
        final errSub = engine.statusStream.listen((s) {
          if (s.state == PlaybackState.error) errorEmissions.add(s);
        });
        addTearDown(errSub.cancel);

        await engine.play(mp4Track);
        final a = adapters.single;
        a.emitError('h264_v4l2m2m: Could not find a valid device');
        a.emitError('Could not open codec.');
        await tester.pump(const Duration(milliseconds: 80));

        a.emitDuration(const Duration(seconds: 20));
        a.emitVideoParams(VideoParams(w: 1280, h: 720));
        a.emitPosition(const Duration(milliseconds: 200));
        await tester.pump(const Duration(seconds: 2));

        expect(
          errorEmissions,
          isEmpty,
          reason:
              'PlayerNotifier must never receive PlaybackState.error (which triggers Track exhausted. Auto-skipping) after software fallback succeeds.',
        );
        expect(engine.currentStatus.state, PlaybackState.playing);
        expect(engine.currentStatus.track?.id, mp4Track.id);
      },
    );

    testWidgets(
      'Recoverable probe error escalates immediately if a real terminal error arrives',
      (tester) async {
        await engine.play(corruptTrack);
        final a = adapters.single;

        a.emitError('Could not open codec.');
        await tester.pump(const Duration(milliseconds: 50));
        expect(engine.currentStatus.state, isNot(PlaybackState.error));

        a.emitError('No video or audio streams selected.');
        await tester.pump();
        expect(engine.currentStatus.state, PlaybackState.error);
        expect(engine.currentStatus.error, 'error:unsupported_format');
      },
    );
  });

  group('Phase 2: Linux graphics capability & MediaKit video strategy', () {
    test('llvmpipe on Wayland selects software video output and hwdec=no', () {
      const caps = LinuxGraphicsCapabilities(
        displayBackend: 'wayland',
        glRenderer: 'llvmpipe (LLVM 21.1.8, 256 bits)',
        glVendor: 'Mesa',
        probeSucceeded: true,
      );
      final strategy = resolveLinuxMediaKitVideoStrategy(caps);
      expect(strategy.enableHardwareAcceleration, isFalse);
      expect(strategy.hwdec, 'no');
      expect(strategy.gpuHwdecInterop, 'no');
      expect(strategy.reason, 'software_renderer_detected');
    });

    test(
      'softpipe, swrast, SwiftShader, and LIBGL_ALWAYS_SOFTWARE select SW',
      () {
        for (final caps in const [
          LinuxGraphicsCapabilities(
            displayBackend: 'wayland',
            glRenderer: 'softpipe',
            probeSucceeded: true,
          ),
          LinuxGraphicsCapabilities(
            displayBackend: 'x11',
            glRenderer: 'Mesa DRI swrast',
            probeSucceeded: true,
          ),
          LinuxGraphicsCapabilities(
            displayBackend: 'wayland',
            glRenderer: 'Google SwiftShader',
            probeSucceeded: true,
          ),
          LinuxGraphicsCapabilities(
            displayBackend: 'wayland',
            libglAlwaysSoftware: true,
          ),
          LinuxGraphicsCapabilities(
            displayBackend: 'wayland',
            galliumDriver: 'llvmpipe',
          ),
        ]) {
          final strategy = resolveLinuxMediaKitVideoStrategy(caps);
          expect(strategy.enableHardwareAcceleration, isFalse);
          expect(strategy.hwdec, 'no');
        }
      },
    );

    test(
      'VirtualBox SVGA3D preserves GL presentation while disabling hwdec and VA-API interop',
      () {
        const caps = LinuxGraphicsCapabilities(
          displayBackend: 'wayland',
          glRenderer: 'SVGA3D; build: RELEASE; LLVM;',
          glVendor: 'VMware, Inc.',
          probeSucceeded: true,
        );
        final strategy = resolveLinuxMediaKitVideoStrategy(caps);
        expect(strategy.enableHardwareAcceleration, isTrue);
        expect(strategy.hwdec, 'no');
        expect(strategy.gpuHwdecInterop, 'no');
        expect(strategy.reason, 'virtualized_gpu_software_decode');
      },
    );

    test(
      'Physical Intel/AMD/NVIDIA GPUs preserve accelerated rendering with hwdec=auto-safe',
      () {
        for (final renderer in const [
          'Mesa Intel(R) Iris(R) Xe Graphics (TGL GT2)',
          'AMD Radeon RX 6700 XT (radeonsi, navi22, LLVM 19.1.0)',
          'NVIDIA GeForce RTX 4070/PCIe/SSE2',
        ]) {
          final strategy = resolveLinuxMediaKitVideoStrategy(
            LinuxGraphicsCapabilities(
              displayBackend: 'wayland',
              glRenderer: renderer,
              probeSucceeded: true,
            ),
          );
          expect(strategy.enableHardwareAcceleration, isTrue);
          expect(strategy.hwdec, 'auto-safe');
          expect(strategy.gpuHwdecInterop, isNull);
          expect(strategy.reason, 'hardware_gpu_detected');
        }
      },
    );

    test(
      'Unconfirmed Wayland Snap/AppImage fails safe to SW rendering to avoid libva-wayland SIGSEGV',
      () {
        final snapStrategy = resolveLinuxMediaKitVideoStrategy(
          const LinuxGraphicsCapabilities(
            displayBackend: 'wayland',
            isSnap: true,
            probeSucceeded: false,
          ),
        );
        expect(snapStrategy.enableHardwareAcceleration, isFalse);
        expect(snapStrategy.hwdec, 'no');

        final appImageStrategy = resolveLinuxMediaKitVideoStrategy(
          const LinuxGraphicsCapabilities(
            displayBackend: 'wayland',
            isAppImage: true,
            probeSucceeded: false,
          ),
        );
        expect(appImageStrategy.enableHardwareAcceleration, isFalse);
        expect(appImageStrategy.hwdec, 'no');
      },
    );

    test(
      'fromEnvironmentOnly parses Wayland, X11, Snap, AppImage, and SW env',
      () {
        final caps = LinuxGraphicsCapabilityProbe.fromEnvironmentOnly({
          'XDG_SESSION_TYPE': 'wayland',
          'WAYLAND_DISPLAY': 'wayland-0',
          'LIBGL_ALWAYS_SOFTWARE': '1',
          'SNAP': '/snap/ppplayer/8',
        });
        expect(caps.isWayland, isTrue);
        expect(caps.isSoftwareRenderer, isTrue);
        expect(caps.isSnap, isTrue);
        expect(caps.isAppImage, isFalse);
      },
    );
  });
}
