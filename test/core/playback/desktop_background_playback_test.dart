import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_chromium_webview/chromium_youtube_player.dart';
import 'package:flutter_chromium_webview/flutter_chromium_webview.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive.dart';
import 'package:media_kit/media_kit.dart' as media_kit;
import 'package:media_kit_video/media_kit_video.dart' as mk;
import 'package:ppplayer/core/models/resolved_video_candidate.dart';
import 'package:ppplayer/core/models/track.dart';
import 'package:ppplayer/core/network_streams/network_stream_service.dart';
import 'package:ppplayer/core/playback/chromium_playback_engine.dart';
import 'package:ppplayer/core/playback/media_handler.dart';
import 'package:ppplayer/core/playback/playback_providers.dart';
import 'package:ppplayer/core/player/player_provider.dart';
import 'package:ppplayer/core/services/settings_provider.dart';
import 'package:ppplayer/main.dart' show bindBackgroundPlaybackProviders;

class _TestPlaybackController implements PlaybackController {
  final _statuses = StreamController<PlaybackStatus>.broadcast();
  final _events = StreamController<PlaybackEvent>.broadcast();
  final List<String> playedTrackIds = [];
  int pauseCalls = 0;
  int stopCalls = 0;
  PlaybackState initialPlayState = PlaybackState.playing;
  PlaybackStatus _status = const PlaybackStatus();
  int _generation = 0;

  @override
  Stream<PlaybackStatus> get statusStream => _statuses.stream;

  @override
  Stream<PlaybackEvent> get eventStream => _events.stream;

  @override
  PlaybackStatus get currentStatus => _status;

  @override
  dynamic get renderer => null;

  @override
  bool get supportsSpeed => false;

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
  bool get supportsVideoFitMode => false;

  void emit(PlaybackStatus status) {
    _status = status;
    _statuses.add(status);
  }

  void emitEnded() {
    emit(_status.copyWith(state: PlaybackState.ended));
  }

  @override
  Future<void> play(
    PlaybackTrack track, {
    Duration startAt = Duration.zero,
    bool play = true,
  }) async {
    playedTrackIds.add(track.id);
    _generation++;
    emit(
      PlaybackStatus(
        track: track,
        state: play ? initialPlayState : PlaybackState.paused,
        position: startAt,
        duration: track.duration ?? const Duration(minutes: 3),
        generation: _generation,
        isIFrameMode: track.sourceType == PlaybackSourceType.online,
        activeVideoId: track.sourceType == PlaybackSourceType.online
            ? track.id
            : null,
      ),
    );
  }

  @override
  Future<void> prepare(PlaybackTrack track, {Duration? position}) async {}

  @override
  Future<void> pause({
    String caller = 'user',
    bool failOnTimeout = false,
  }) async {
    pauseCalls++;
    emit(_status.copyWith(state: PlaybackState.paused));
  }

  @override
  Future<void> resume() async {
    emit(_status.copyWith(state: PlaybackState.playing));
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    _status = const PlaybackStatus(state: PlaybackState.idle);
    _statuses.add(_status);
  }

  @override
  Future<void> seekTo(Duration position) async {}

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<void> setSubtitleTrack(String? uri) async {}

  @override
  Future<void> setSubtitleDelay(Duration delay) async {}

  @override
  Future<void> setSubtitleAppearance({
    double? textSize,
    int? backgroundColor,
  }) async {}

  @override
  Future<void> dispose() async {
    await _statuses.close();
    await _events.close();
  }
}

class _TestPlaybackService extends Fake implements PlaybackService {
  _TestPlaybackService({this.candidatesBySpotifyId = const {}});

  final Map<String, List<ResolvedVideoCandidate>> candidatesBySpotifyId;

  @override
  Future<List<ResolvedVideoCandidate>> resolveCandidates(
    Track track,
    String? regionCode,
  ) async {
    final override = candidatesBySpotifyId[track.spotifyId];
    if (override != null) return override;
    return [
      ResolvedVideoCandidate(
        videoId: track.youtubeVideoId ?? 'video000001',
        title: track.name,
        channel: track.artistName,
        confidenceScore: 1.0,
      ),
    ];
  }

  @override
  Future<void> cacheYoutubeId(String spotifyId, String? youtubeId) async {}

  @override
  Future<void> recordPlay(Track track) async {}

  @override
  Future<void> prefetchNext(Track track, String? regionCode) async {}
}

class _TestSettingsNotifier extends SettingsNotifier {
  @override
  SettingsState build() => SettingsState(
    selectedCountry: 'US',
    showVideo: true,
    themeIndex: 0,
    performanceMode: PerformanceMode.high,
    lowDataMode: false,
    autoplayEnabled: false,
    isLoaded: true,
  );
}

class _TestNetworkStreamService extends Fake implements NetworkStreamService {
  @override
  Future<ExtractedStream?> extractDirectStreamUrl(String videoUrl) async =>
      ExtractedStream(url: videoUrl);
}

class _FakeFallbackController extends Fake implements PlaybackController {
  final _statuses = StreamController<PlaybackStatus>.broadcast(sync: true);
  final _events = StreamController<PlaybackEvent>.broadcast(sync: true);

  @override
  Stream<PlaybackStatus> get statusStream => _statuses.stream;

  @override
  Stream<PlaybackEvent> get eventStream => _events.stream;

  @override
  PlaybackStatus get currentStatus => const PlaybackStatus();

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    await _statuses.close();
    await _events.close();
  }
}

class _FakeYoutubePlayer extends Fake
    implements ChromiumYoutubePlayerController {
  final messages = StreamController<Map<String, Object?>>.broadcast(sync: true);
  final calls = <String>[];
  final controller = ChromiumWebViewController();
  bool disposed = false;

  @override
  Stream<Map<String, Object?>> get events => messages.stream;

  @override
  ChromiumWebViewController get webViewController => controller;

  @override
  Future<void> initialize() async {}

  @override
  Future<void> loadVideoById({
    required String videoId,
    double startSeconds = 0,
    double? endSeconds,
  }) async {
    calls.add('load:$videoId:${startSeconds.round()}');
  }

  @override
  Future<void> pauseVideo() async => calls.add('pause');

  @override
  Future<void> playVideo() async => calls.add('play');

  @override
  Future<void> setVolume(int volume) async => calls.add('volume:$volume');

  @override
  Future<double> get duration async => 180.0;

  @override
  Future<void> dispose() async {
    disposed = true;
    calls.add('dispose');
    await messages.close();
  }
}

class _FakeVideoPlaybackController extends Fake implements PlaybackController {
  final _statuses = StreamController<PlaybackStatus>.broadcast();
  final _events = StreamController<PlaybackEvent>.broadcast();
  final mk.VideoController videoController;

  _FakeVideoPlaybackController(this.videoController);

  @override
  dynamic get renderer => videoController;

  @override
  Stream<PlaybackStatus> get statusStream => _statuses.stream;

  @override
  Stream<PlaybackEvent> get eventStream => _events.stream;

  @override
  PlaybackStatus get currentStatus => const PlaybackStatus();

  @override
  Future<void> dispose() async {
    await _statuses.close();
    await _events.close();
  }
}

class _FakeVideoController extends Fake implements mk.VideoController {
  @override
  final media_kit.Player player;

  _FakeVideoController(this.player);

  @override
  final ValueNotifier<mk.PlatformVideoController?> notifier =
      ValueNotifier<mk.PlatformVideoController?>(null);

  @override
  final ValueNotifier<int?> id = ValueNotifier<int?>(null);

  @override
  final ValueNotifier<Rect?> rect = ValueNotifier<Rect?>(null);
}

class _FakeMkPlayer extends Fake implements media_kit.Player {
  @override
  media_kit.PlatformPlayer? get platform => null;

  @override
  late final media_kit.PlayerState state = media_kit.PlayerState();

  @override
  late final media_kit.PlayerStream stream = const media_kit.PlayerStream(
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
    Stream.empty(),
  );
}

Track _onlineTrack(String spotifyId, String videoId, String name) => Track(
  spotifyId: spotifyId,
  name: name,
  artistName: 'Test Artist',
  artistId: 'artist1',
  albumName: 'Test Album',
  albumId: 'album1',
  albumImage: '',
  durationMs: 180000,
  sourceType: TrackSourceType.online,
  youtubeVideoId: videoId,
);

Track _localTrack(String id, String path, String name) => Track.fromLocalFile(
  libraryId: id,
  name: name,
  artistName: 'Local Artist',
  albumName: 'Local Album',
  localFilePath: path,
  durationMs: 15000,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'online track automatically advances across repeat/shuffle/transitions and syncs Now Playing while desktop window is minimized/hidden (TickerMode=false)',
    timeout: const Timeout(Duration(seconds: 20)),
    (tester) async {
      final hiveDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('ppplayer_bg_online_'),
      );
      await tester.runAsync(() async {
        Hive.init(hiveDir!.path);
        await Hive.openBox('player_state');
      });

      final controller = _TestPlaybackController();
      final macosCalls = <MethodCall>[];
      const macosChannel = MethodChannel(
        'com.ppplayer.app/macos_media_controls',
      );
      const dockChannel = MethodChannel('com.ppplayer/dock_menu');
      final dockCalls = <MethodCall>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(macosChannel, (call) async {
        macosCalls.add(call);
        return null;
      });
      messenger.setMockMethodCallHandler(dockChannel, (call) async {
        dockCalls.add(call);
        return null;
      });

      late ProviderContainer container;
      final handler = PpPlayerAudioHandler(
        () => container,
        enableIosCommands: false,
        enableMacosCommands: true,
        enableAndroidLifecycle: false,
      );
      container = ProviderContainer(
        overrides: [
          playbackControllerProvider.overrideWithValue(controller),
          playbackServiceProvider.overrideWithValue(_TestPlaybackService()),
          networkStreamServiceProvider.overrideWithValue(
            _TestNetworkStreamService(),
          ),
          settingsProvider.overrideWith(_TestSettingsNotifier.new),
          audioHandlerProvider.overrideWithValue(handler),
        ],
      );
      final bgSubs = bindBackgroundPlaybackProviders(
        container,
        enableMacOSDockMenu: true,
      );

      try {
        final track1 = _onlineTrack('sp1', 'videoAAAAAA', 'Track One');
        final track2 = _onlineTrack('sp2', 'videoBBBBBB', 'Track Two');

        var hidden = false;
        late void Function(void Function()) setHostState;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: StatefulBuilder(
              builder: (context, setState) {
                setHostState = setState;
                return TickerMode(
                  enabled: !hidden,
                  child: MaterialApp(
                    home: Consumer(
                      builder: (context, ref, _) {
                        final player = ref.watch(playerProvider);
                        final status = ref.watch(playbackStatusProvider).value;
                        return Text(
                          '${player.currentTrack?.name}:${status?.state.name}',
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        );

        final notifier = container.read(playerProvider.notifier);
        await tester.runAsync(() => notifier.persistenceSettled);
        await tester.runAsync(() => notifier.playTracks([track1, track2]));
        await tester.pump();

        expect(controller.playedTrackIds, ['videoAAAAAA']);
        expect(container.read(playerProvider).currentIndex, 0);
        expect(container.read(playerProvider).isPlaying, isTrue);

        // Minimize / hide desktop window -> TickerMode becomes false.
        setHostState(() => hidden = true);
        await tester.pump();

        // Track 1 ends while minimized -> must advance to Track 2 and update Now Playing.
        controller.emitEnded();
        await tester.pump(const Duration(milliseconds: 50));

        expect(controller.playedTrackIds, ['videoAAAAAA', 'videoBBBBBB']);
        expect(container.read(playerProvider).currentIndex, 1);
        expect(container.read(playerProvider).currentTrack?.name, 'Track Two');
        expect(handler.mediaItem.value?.id, 'videoBBBBBB');
        expect(macosCalls.last.arguments, containsPair('title', 'Track Two'));
        expect(macosCalls.last.arguments, containsPair('playing', true));

        // RepeatMode.one replays current track (Track 2) while still minimized.
        await notifier.cycleRepeat(); // none -> one
        await tester.pump();
        controller.emitEnded();
        await tester.pump(const Duration(milliseconds: 50));

        expect(controller.playedTrackIds, [
          'videoAAAAAA',
          'videoBBBBBB',
          'videoBBBBBB',
        ]);
        expect(container.read(playerProvider).currentIndex, 1);
        expect(handler.mediaItem.value?.id, 'videoBBBBBB');

        // RepeatMode.all wraps from Track 2 back to Track 1 while still minimized.
        await notifier.cycleRepeat(); // one -> all
        await tester.pump();
        controller.emitEnded();
        await tester.pump(const Duration(milliseconds: 50));

        expect(controller.playedTrackIds, [
          'videoAAAAAA',
          'videoBBBBBB',
          'videoBBBBBB',
          'videoAAAAAA',
        ]);
        expect(container.read(playerProvider).currentIndex, 0);
        expect(handler.mediaItem.value?.id, 'videoAAAAAA');

        // Shuffle mode also advances cleanly while minimized.
        notifier.toggleShuffle();
        await tester.pump();
        controller.emitEnded();
        await tester.pump(const Duration(milliseconds: 50));

        expect(controller.playedTrackIds.length, 5);

        // Restore window: UI syncs immediately without re-triggering play/reload.
        setHostState(() => hidden = false);
        await tester.pump();
        final currentName = container.read(playerProvider).currentTrack?.name;
        expect(find.text('$currentName:playing'), findsOneWidget);
        expect(controller.playedTrackIds.length, 5);
        expect(dockCalls, isNotEmpty);
      } finally {
        for (final sub in bgSubs) {
          sub.close();
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        messenger.setMockMethodCallHandler(macosChannel, null);
        messenger.setMockMethodCallHandler(dockChannel, null);
        final notifier = container.read(playerProvider.notifier);
        container.dispose();
        await tester.runAsync(() async {
          await notifier.persistenceSettled;
          await controller.dispose();
          await Hive.close();
          if (hiveDir != null && await hiveDir.exists()) {
            await hiveDir.delete(recursive: true);
          }
        });
      }
    },
  );

  testWidgets(
    'local audio track advances automatically and survives rapid minimize/hide/focus cycles while TickerMode=false',
    timeout: const Timeout(Duration(seconds: 20)),
    (tester) async {
      final prevPlatform = debugDefaultTargetPlatformOverride;
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      final hiveDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('ppplayer_bg_local_'),
      );
      final file1 = File('${hiveDir!.path}/track1.wav');
      final file2 = File('${hiveDir.path}/track2.wav');
      await tester.runAsync(() async {
        await file1.writeAsBytes(const [1, 2, 3, 4]);
        await file2.writeAsBytes(const [1, 2, 3, 4]);
        Hive.init(hiveDir.path);
        await Hive.openBox('player_state');
      });

      final controller = _TestPlaybackController();
      late ProviderContainer container;
      final handler = PpPlayerAudioHandler(
        () => container,
        enableIosCommands: false,
        enableMacosCommands: false,
        enableAndroidLifecycle: false,
      );
      container = ProviderContainer(
        overrides: [
          playbackControllerProvider.overrideWithValue(controller),
          playbackServiceProvider.overrideWithValue(_TestPlaybackService()),
          networkStreamServiceProvider.overrideWithValue(
            _TestNetworkStreamService(),
          ),
          settingsProvider.overrideWith(_TestSettingsNotifier.new),
          audioHandlerProvider.overrideWithValue(handler),
        ],
      );
      final bgSubs = bindBackgroundPlaybackProviders(
        container,
        enableMacOSDockMenu: false,
      );

      try {
        final local1 = _localTrack('local:1', file1.path, 'Local One');
        final local2 = _localTrack('local:2', file2.path, 'Local Two');

        var hidden = false;
        late void Function(void Function()) setHostState;

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: StatefulBuilder(
              builder: (context, setState) {
                setHostState = setState;
                return TickerMode(
                  enabled: !hidden,
                  child: MaterialApp(
                    home: Consumer(
                      builder: (context, ref, _) {
                        final player = ref.watch(playerProvider);
                        return Text(player.currentTrack?.name ?? 'none');
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        );

        final notifier = container.read(playerProvider.notifier);
        await tester.runAsync(() => notifier.persistenceSettled);
        await tester.runAsync(() => notifier.playTracks([local1, local2]));
        await tester.pump();

        expect(controller.playedTrackIds, ['local:1']);

        // Rapid minimize/restore + inactive/resumed cycles must not pause or reload.
        for (int i = 0; i < 10; i++) {
          final isHidden = i.isEven;
          setHostState(() => hidden = isHidden);
          tester.binding.handleAppLifecycleStateChanged(
            isHidden ? AppLifecycleState.hidden : AppLifecycleState.resumed,
          );
          await tester.pump();
          tester.binding.handleAppLifecycleStateChanged(
            AppLifecycleState.inactive,
          );
          await tester.pump();
        }
        setHostState(() => hidden = true);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
        await tester.pump();

        expect(controller.pauseCalls, 0);
        expect(controller.playedTrackIds, ['local:1']);

        await tester.runAsync(() async {
          controller.emitEnded();
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump(const Duration(milliseconds: 50));

        expect(controller.playedTrackIds, ['local:1', 'local:2']);
        expect(container.read(playerProvider).currentIndex, 1);
        expect(container.read(playerProvider).currentTrack?.name, 'Local Two');
      } finally {
        debugDefaultTargetPlatformOverride = prevPlatform;
        for (final sub in bgSubs) {
          sub.close();
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        final notifier = container.read(playerProvider.notifier);
        container.dispose();
        await tester.runAsync(() async {
          await notifier.persistenceSettled;
          await controller.dispose();
          await Hive.close();
          if (await hiveDir.exists()) {
            await hiveDir.delete(recursive: true);
          }
        });
      }
    },
  );

  test(
    'ChromiumPlaybackEngine.setWindowHidden throttles rendering while hidden, keeps new tracks throttled, restores on show, and never reclaims playing browser',
    () async {
      const track1 = PlaybackTrack(
        id: 'dQw4w9WgXcQ',
        title: 'Track 1',
        artist: 'Artist',
        sourceType: PlaybackSourceType.online,
      );
      const track2 = PlaybackTrack(
        id: 'abc123DEF45',
        title: 'Track 2',
        artist: 'Artist',
        sourceType: PlaybackSourceType.online,
      );
      final fallback = _FakeFallbackController();
      final created = <_FakeYoutubePlayer>[];
      final engine = ChromiumPlaybackEngine(
        fallback: fallback,
        initializeCef: () async {},
        createPlayer: () {
          final p = _FakeYoutubePlayer();
          created.add(p);
          return p;
        },
        idleBrowserReleaseDelay: const Duration(milliseconds: 50),
      );
      addTearDown(engine.dispose);

      await engine.play(track1);
      created.first.messages.add({'StateChange': 1});
      expect(engine.isRenderingActive, isTrue);

      // Minimizing/hiding sets windowHidden -> rendering throttled, playback alive.
      engine.setWindowHidden(true);
      expect(engine.isWindowHidden, isTrue);
      expect(engine.isRenderingActive, isFalse);
      expect(created.first.calls, isNot(contains('pause')));

      // Even if surface visibility toggles while minimized, rendering stays off.
      engine.setSurfaceVisible(false);
      engine.setSurfaceVisible(true);
      expect(engine.isRenderingActive, isFalse);

      // Starting next track while window is hidden keeps rendering throttled.
      await engine.play(track2);
      created.last.messages.add({'StateChange': 1});
      expect(engine.isRenderingActive, isFalse);

      // Stay hidden past idleBrowserReleaseDelay -> actively playing browser stays alive.
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(engine.hasActiveBrowser, isTrue);
      expect(created.last.disposed, isFalse);

      // Restoring window immediately restores 60fps rendering.
      engine.setWindowHidden(false);
      expect(engine.isRenderingActive, isTrue);
    },
  );

  testWidgets(
    'PlaybackView configures media_kit Video with pauseUponEnteringBackgroundMode=false on macOS',
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    (tester) async {
      final fakePlayer = _FakeMkPlayer();
      final fakeVideoController = _FakeVideoController(fakePlayer);
      final controller = _FakeVideoPlaybackController(fakeVideoController);
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: PlaybackView(
            controller: controller,
            status: const PlaybackStatus(
              state: PlaybackState.playing,
              hasVideo: true,
            ),
          ),
        ),
      );

      final videoWidget = tester.widget<mk.Video>(find.byType(mk.Video));
      expect(videoWidget.pauseUponEnteringBackgroundMode, isFalse);
      expect(videoWidget.resumeUponEnteringForegroundMode, isFalse);
    },
  );

  testWidgets(
    'minimized background playback fails over YouTube error 152 across candidates and skips exhausted tracks (TickerMode=false)',
    timeout: const Timeout(Duration(seconds: 20)),
    (tester) async {
      final hiveDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('ppplayer_bg_failover_'),
      );
      await tester.runAsync(() async {
        Hive.init(hiveDir!.path);
        await Hive.openBox('player_state');
      });

      final controller = _TestPlaybackController();
      final service = _TestPlaybackService(
        candidatesBySpotifyId: {
          'sp1': const [
            ResolvedVideoCandidate(
              videoId: 'bad152candA',
              title: 'Track One Bad',
              channel: 'Artist',
              confidenceScore: 1.0,
            ),
            ResolvedVideoCandidate(
              videoId: 'goodcand11B',
              title: 'Track One Good',
              channel: 'Artist',
              confidenceScore: 0.9,
            ),
          ],
          'sp2': const [
            ResolvedVideoCandidate(
              videoId: 'bad152onlyC',
              title: 'Track Two Only Bad',
              channel: 'Artist',
              confidenceScore: 1.0,
            ),
          ],
          'sp3': const [
            ResolvedVideoCandidate(
              videoId: 'goodtrack3D',
              title: 'Track Three Good',
              channel: 'Artist',
              confidenceScore: 1.0,
            ),
          ],
        },
      );
      final container = ProviderContainer(
        overrides: [
          playbackControllerProvider.overrideWithValue(controller),
          playbackServiceProvider.overrideWithValue(service),
          networkStreamServiceProvider.overrideWithValue(
            _TestNetworkStreamService(),
          ),
          settingsProvider.overrideWith(_TestSettingsNotifier.new),
        ],
      );
      final bgSubs = bindBackgroundPlaybackProviders(
        container,
        enableMacOSDockMenu: false,
      );

      try {
        final track1 = _onlineTrack('sp1', 'bad152candA', 'Track One');
        final track2 = _onlineTrack('sp2', 'bad152onlyC', 'Track Two');
        final track3 = _onlineTrack('sp3', 'goodtrack3D', 'Track Three');

        var hidden = true;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: TickerMode(
              enabled: !hidden,
              child: MaterialApp(
                home: Consumer(
                  builder: (context, ref, _) {
                    final player = ref.watch(playerProvider);
                    return Text(player.currentTrack?.name ?? 'none');
                  },
                ),
              ),
            ),
          ),
        );

        final notifier = container.read(playerProvider.notifier);
        await tester.runAsync(() => notifier.persistenceSettled);
        await tester.runAsync(
          () => notifier.playTracks([track1, track2, track3]),
        );
        await tester.pump();

        expect(controller.playedTrackIds, ['bad152candA']);

        // Candidate #0 fails with YouTube error 152 while minimized -> fail over to candidate #1.
        await tester.runAsync(() async {
          controller.emit(
            controller.currentStatus.copyWith(
              state: PlaybackState.error,
              error: 'unavailable_media:152',
            ),
          );
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump(const Duration(milliseconds: 50));

        expect(controller.playedTrackIds, ['bad152candA', 'goodcand11B']);
        expect(container.read(playerProvider).currentIndex, 0);
        expect(container.read(playerProvider).isPlaying, isTrue);

        // Track 1 ends -> Track 2 loads, fails its sole candidate with 152 -> auto-skips to Track 3.
        await tester.runAsync(() async {
          controller.emitEnded();
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump(const Duration(milliseconds: 50));
        expect(controller.playedTrackIds.last, 'bad152onlyC');

        await tester.runAsync(() async {
          controller.emit(
            controller.currentStatus.copyWith(
              state: PlaybackState.error,
              error: 'unavailable_media:152',
            ),
          );
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump(const Duration(milliseconds: 50));

        expect(controller.playedTrackIds.last, 'goodtrack3D');
        expect(container.read(playerProvider).currentIndex, 2);
        expect(
          container.read(playerProvider).currentTrack?.name,
          'Track Three',
        );
        expect(container.read(playerProvider).isPlaying, isTrue);
      } finally {
        for (final sub in bgSubs) {
          sub.close();
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        final notifier = container.read(playerProvider.notifier);
        container.dispose();
        await tester.runAsync(() async {
          await notifier.persistenceSettled;
          await controller.dispose();
          await Hive.close();
          if (await hiveDir!.exists()) {
            await hiveDir.delete(recursive: true);
          }
        });
      }
    },
  );

  testWidgets(
    'bounded failure exhaustion halts cleanly after 5 consecutive unplayable tracks and duplicate ended events do not double-skip while minimized',
    timeout: const Timeout(Duration(seconds: 20)),
    (tester) async {
      final hiveDir = await tester.runAsync(
        () => Directory.systemTemp.createTemp('ppplayer_bg_exhaust_'),
      );
      await tester.runAsync(() async {
        Hive.init(hiveDir!.path);
        await Hive.openBox('player_state');
      });

      final controller = _TestPlaybackController();
      final tracks = List<Track>.generate(
        7,
        (i) => _onlineTrack('sp_$i', 'badVid0000$i', 'Track $i'),
      );
      final service = _TestPlaybackService(
        candidatesBySpotifyId: {
          for (final t in tracks)
            t.spotifyId: [
              ResolvedVideoCandidate(
                videoId: t.youtubeVideoId!,
                title: t.name,
                channel: 'Artist',
                confidenceScore: 1.0,
              ),
            ],
        },
      );
      final container = ProviderContainer(
        overrides: [
          playbackControllerProvider.overrideWithValue(controller),
          playbackServiceProvider.overrideWithValue(service),
          networkStreamServiceProvider.overrideWithValue(
            _TestNetworkStreamService(),
          ),
          settingsProvider.overrideWith(_TestSettingsNotifier.new),
        ],
      );
      final bgSubs = bindBackgroundPlaybackProviders(
        container,
        enableMacOSDockMenu: false,
      );

      try {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: TickerMode(
              enabled: false,
              child: MaterialApp(
                home: Consumer(
                  builder: (context, ref, _) {
                    final player = ref.watch(playerProvider);
                    return Text(player.currentTrack?.name ?? 'none');
                  },
                ),
              ),
            ),
          ),
        );

        final notifier = container.read(playerProvider.notifier);
        controller.initialPlayState = PlaybackState.preparing;
        await tester.runAsync(() => notifier.persistenceSettled);
        await tester.runAsync(() => notifier.playTracks(tracks));
        await tester.pump();

        // Fail 5 consecutive tracks with 152 while minimized -> must stop retrying at threshold 5.
        for (int i = 0; i < 5; i++) {
          await tester.runAsync(() async {
            controller.emit(
              controller.currentStatus.copyWith(
                state: PlaybackState.error,
                error: 'unavailable_media:152',
              ),
            );
            await Future<void>.delayed(const Duration(milliseconds: 50));
          });
          await tester.pump(const Duration(milliseconds: 50));
        }

        final stateAfterExhaust = container.read(playerProvider);
        expect(stateAfterExhaust.loadError, isNotNull);
        expect(
          stateAfterExhaust.loadError,
          'Playback failed for all available sources',
        );
        final playCountAtHalt = controller.playedTrackIds.length;
        expect(playCountAtHalt, 5);

        // Emitting another error does not cause an infinite retry loop.
        await tester.runAsync(() async {
          controller.emit(
            controller.currentStatus.copyWith(
              state: PlaybackState.error,
              error: 'unavailable_media:152',
            ),
          );
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        expect(controller.playedTrackIds.length, playCountAtHalt);

        // Reset queue with playable tracks & verify duplicate ended emissions advance only once.
        controller.initialPlayState = PlaybackState.playing;
        final ok1 = _onlineTrack('ok1', 'okVideo0001', 'OK One');
        final ok2 = _onlineTrack('ok2', 'okVideo0002', 'OK Two');
        final ok3 = _onlineTrack('ok3', 'okVideo0003', 'OK Three');
        await tester.runAsync(() => notifier.playTracks([ok1, ok2, ok3]));
        await tester.pump();
        expect(container.read(playerProvider).currentIndex, 0);

        await tester.runAsync(() async {
          controller.emitEnded();
          controller.emitEnded();
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pump(const Duration(milliseconds: 50));
        expect(container.read(playerProvider).currentIndex, 1);
        expect(container.read(playerProvider).currentTrack?.name, 'OK Two');
      } finally {
        for (final sub in bgSubs) {
          sub.close();
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        final notifier = container.read(playerProvider.notifier);
        container.dispose();
        await tester.runAsync(() async {
          await notifier.persistenceSettled;
          await controller.dispose();
          await Hive.close();
          if (await hiveDir!.exists()) {
            await hiveDir.delete(recursive: true);
          }
        });
      }
    },
  );
}
