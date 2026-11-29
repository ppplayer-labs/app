import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/player/player_provider.dart';

/// Equalizer bars. Animates at a low-overhead discrete cadence (~11.1 Hz) only
/// while [animating] is true, [TickerMode] is enabled, and platform reduced
/// motion ([MediaQueryData.disableAnimations]) is not active; otherwise the
/// bars are frozen in a fixed static pose with zero timers or tickers running.
class AnimatedEqualizer extends StatefulWidget {
  final Color color;
  final double size;
  final bool animating;

  const AnimatedEqualizer({
    super.key,
    required this.color,
    this.size = 16.0,
    this.animating = true,
  });

  /// Discrete update interval (~11.1 distinct visual updates per second).
  static const Duration stepInterval = Duration(milliseconds: 90);

  /// Quantized phase steps per 810 ms animation cycle.
  static const int stepCount = 9;

  @override
  State<AnimatedEqualizer> createState() => AnimatedEqualizerState();
}

@visibleForTesting
class AnimatedEqualizerState extends State<AnimatedEqualizer> {
  static const double _staticValue = 0.3;

  final ValueNotifier<int> _stepNotifier = ValueNotifier<int>(0);
  Timer? _timer;
  bool _tickerEnabled = true;
  bool _disableAnimations = false;

  @visibleForTesting
  bool get isTimerActive => _timer?.isActive ?? false;

  @visibleForTesting
  int get currentStep => _stepNotifier.value;

  bool get _shouldAnimate =>
      widget.animating && _tickerEnabled && !_disableAnimations;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final nextTickerEnabled = TickerMode.valuesOf(context).enabled;
    final nextDisableAnimations = MediaQuery.disableAnimationsOf(context);
    if (nextTickerEnabled != _tickerEnabled ||
        nextDisableAnimations != _disableAnimations) {
      _tickerEnabled = nextTickerEnabled;
      _disableAnimations = nextDisableAnimations;
    }
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant AnimatedEqualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animating != widget.animating) {
      _syncTimer();
    }
  }

  void _syncTimer() {
    if (_shouldAnimate) {
      _timer ??= Timer.periodic(AnimatedEqualizer.stepInterval, (_) {
        if (!mounted) {
          _stopTimer();
          return;
        }
        _stepNotifier.value =
            (_stepNotifier.value + 1) % AnimatedEqualizer.stepCount;
      });
    } else {
      _stopTimer();
      // Reset to static pose when paused, off-screen, or under reduced motion.
      if (_stepNotifier.value != -1) {
        _stepNotifier.value = -1;
      }
    }
  }

  void _stopTimer() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stopTimer();
    _stepNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: CustomPaint(
          painter: _EqualizerPainter(
            stepNotifier: _stepNotifier,
            color: widget.color,
            staticValue: _staticValue,
          ),
        ),
      ),
    );
  }
}

/// Shared "currently active track" indicator. Its animation follows the real
/// playback state ([PlayerState.isPlaying], synced from the playback engine)
/// and only this small widget rebuilds when that flag changes.
class PlaybackIndicator extends ConsumerWidget {
  const PlaybackIndicator({super.key, required this.color, this.size = 16.0});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playing = ref.watch(playerProvider.select((s) => s.isPlaying));
    return AnimatedEqualizer(color: color, size: size, animating: playing);
  }
}

class _EqualizerPainter extends CustomPainter {
  _EqualizerPainter({
    required this.stepNotifier,
    required this.color,
    required this.staticValue,
  }) : super(repaint: stepNotifier);

  final ValueNotifier<int> stepNotifier;
  final Color color;
  final double staticValue;

  static const double _barWidth = 3.0;
  static const Radius _barRadius = Radius.circular(1.5);
  static const List<double> _phaseOffsets = <double>[0.0, 1.0, 2.0];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final step = stepNotifier.value;
    final normalizedPhase = step < 0
        ? staticValue
        : step / AnimatedEqualizer.stepCount;
    final t = normalizedPhase * 2 * math.pi;

    // Match MainAxisAlignment.spaceEvenly spacing for 3 bars of width 3.0.
    final gap = math.max(0.0, (size.width - (_barWidth * 3)) / 4);
    for (var i = 0; i < _phaseOffsets.length; i++) {
      final wave = math.sin(t + _phaseOffsets[i]);
      final heightFactor = 0.3 + 0.7 * ((wave + 1) / 2);
      final barHeight = size.height * heightFactor;
      final left = gap + i * (_barWidth + gap);
      final top = size.height - barHeight;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, _barWidth, barHeight),
          _barRadius,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _EqualizerPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.staticValue != staticValue ||
      oldDelegate.stepNotifier != stepNotifier;
}
