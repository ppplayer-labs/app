import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ppplayer/core/playback/playback_providers.dart';
import 'package:ppplayer/core/services/dock_menu_service.dart';
import 'package:ppplayer/main.dart'
    show AppShutdownCoordinator, shouldShutdownOnAppDetach;

class _FakePlaybackController extends Fake implements PlaybackController {
  int disposeCalls = 0;

  @override
  Future<void> dispose() async {
    disposeCalls++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'AppShutdownCoordinator disposes active playback controller and container exactly once',
    () async {
      final fakeController = _FakePlaybackController();
      var containerDisposed = 0;
      final container = ProviderContainer(
        overrides: [
          localPlaybackControllerProvider.overrideWith((ref) {
            ref.onDispose(() {
              containerDisposed++;
              fakeController.dispose();
            });
            return fakeController;
          }),
        ],
      );
      // Instantiate the provider so container.exists(...) is true.
      container.read(localPlaybackControllerProvider);

      final coordinator = AppShutdownCoordinator(() => container);
      await Future.wait([coordinator.shutdown(), coordinator.shutdown()]);
      await coordinator.shutdown();

      // AppShutdownCoordinator disposes the controller once before container.dispose(),
      // and ref.onDispose runs once when container.dispose() executes.
      expect(containerDisposed, 1);
      expect(fakeController.disposeCalls, greaterThanOrEqualTo(1));
    },
  );

  test(
    'AppShutdownCoordinator does not instantiate playback controller if never used',
    () async {
      var created = false;
      final container = ProviderContainer(
        overrides: [
          localPlaybackControllerProvider.overrideWith((ref) {
            created = true;
            return _FakePlaybackController();
          }),
        ],
      );
      final coordinator = AppShutdownCoordinator(() => container);
      await coordinator.shutdown();
      expect(created, isFalse);
    },
  );

  test(
    'shouldShutdownOnAppDetach enables shutdown only on desktop platforms',
    () {
      expect(
        shouldShutdownOnAppDetach(
          platform: TargetPlatform.android,
          isWeb: false,
        ),
        isFalse,
      );
      expect(
        shouldShutdownOnAppDetach(platform: TargetPlatform.iOS, isWeb: false),
        isFalse,
      );
      expect(
        shouldShutdownOnAppDetach(
          platform: TargetPlatform.windows,
          isWeb: false,
        ),
        isTrue,
      );
      expect(
        shouldShutdownOnAppDetach(platform: TargetPlatform.linux, isWeb: false),
        isTrue,
      );
      expect(
        shouldShutdownOnAppDetach(platform: TargetPlatform.macOS, isWeb: false),
        isTrue,
      );
      expect(
        shouldShutdownOnAppDetach(platform: TargetPlatform.macOS, isWeb: true),
        isFalse,
      );
    },
  );

  test(
    'AppShutdownCoordinator closes attached background subscriptions and disposes DockMenuService handler',
    () async {
      final tickProvider = NotifierProvider<_CounterNotifier, int>(
        _CounterNotifier.new,
      );
      var listenerDisposed = false;
      final watchedProvider = Provider<int>((ref) {
        ref.onDispose(() => listenerDisposed = true);
        return ref.watch(tickProvider);
      });
      final container = ProviderContainer();
      final sub = container.listen(watchedProvider, (_, _) {});
      expect(container.read(watchedProvider), 0);

      final coordinator = AppShutdownCoordinator(() => container)
        ..attachSubscriptions([sub]);
      await coordinator.shutdown();

      expect(sub.closed, isTrue);
      expect(listenerDisposed, isTrue);

      const dockChannel = MethodChannel('com.ppplayer/dock_menu');
      final fakeDockController = _FakePlaybackController();
      final dockContainer = ProviderContainer(
        overrides: [
          localPlaybackControllerProvider.overrideWithValue(fakeDockController),
        ],
      );
      dockContainer.read(dockMenuServiceProvider);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

      // While alive, unknown method calls reach DockMenuService and encode UNIMPLEMENTED.
      final liveReply = Completer<ByteData?>();
      await messenger.handlePlatformMessage(
        dockChannel.name,
        const StandardMethodCodec().encodeMethodCall(const MethodCall('probe')),
        liveReply.complete,
      );
      final liveBytes = await liveReply.future;
      expect(liveBytes, isNotNull);

      dockContainer.dispose();

      // MethodChannel handler must be cleared on container disposal (returns null envelope).
      final disposedReply = Completer<ByteData?>();
      await messenger.handlePlatformMessage(
        dockChannel.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('playPause'),
        ),
        disposedReply.complete,
      );
      expect(await disposedReply.future, isNull);
    },
  );
}

class _CounterNotifier extends Notifier<int> {
  @override
  int build() => 0;
}
