import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../app/theme.dart';

class PlayerSeekGestures extends StatefulWidget {
  const PlayerSeekGestures({
    super.key,
    required this.controller,
    required this.stepSeconds,
    required this.onSeek,
    required this.onSingleTap,
  });

  final VideoPlayerController? controller;
  final int stepSeconds;
  final ValueChanged<Duration> onSeek;
  final VoidCallback onSingleTap;

  @override
  State<PlayerSeekGestures> createState() => _PlayerSeekGesturesState();
}

class _PlayerSeekGesturesState extends State<PlayerSeekGestures> {
  static const tapWindow = Duration(milliseconds: 350);
  static const feedbackDuration = Duration(milliseconds: 650);

  Timer? _tapTimer, _feedbackTimer;
  int _tapDirection = 0, _tapCount = 0, _feedbackDirection = 1;
  int _seconds = 0, _pulse = 0;
  Duration _origin = Duration.zero;
  bool _feedbackVisible = false;

  void _tap(int direction) {
    final continuing =
        _tapTimer?.isActive == true && _tapDirection == direction;
    _tapTimer?.cancel();
    _tapDirection = direction;
    _tapCount = continuing ? _tapCount + 1 : 1;
    _tapTimer = Timer(tapWindow, () {
      if (_tapCount == 1) widget.onSingleTap();
    });

    final value = widget.controller?.value;
    if (_tapCount < 2 ||
        value == null ||
        !value.isInitialized ||
        value.hasError)
      return;
    if (_tapCount == 2) _origin = value.position;
    final milliseconds =
        (_origin.inMilliseconds +
                direction * (_tapCount - 1) * widget.stepSeconds * 1000)
            .clamp(0, value.duration.inMilliseconds);
    final target = Duration(milliseconds: milliseconds);
    _feedbackTimer?.cancel();
    setState(() {
      _feedbackDirection = direction;
      _seconds = ((target - _origin).inMilliseconds.abs() / 1000).round();
      _feedbackVisible = true;
      _pulse++;
    });
    _feedbackTimer = Timer(feedbackDuration, () {
      setState(() => _feedbackVisible = false);
    });
    widget.onSeek(target);
  }

  @override
  void didUpdateWidget(covariant PlayerSeekGestures oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller ||
        oldWidget.stepSeconds != widget.stepSeconds) {
      _tapTimer?.cancel();
      _feedbackTimer?.cancel();
      _feedbackVisible = false;
    }
  }

  @override
  void dispose() {
    _tapTimer?.cancel();
    _feedbackTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final forward = _feedbackDirection > 0;
    final sign = forward ? '+' : '−';
    final label = _seconds == 0 ? '0 с' : '$sign$_seconds с';
    return Stack(
      fit: StackFit.expand,
      children: [
        Row(
          children: [
            for (final direction in [-1, 1])
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _tap(direction),
                ),
              ),
          ],
        ),
        IgnorePointer(
          child: Align(
            alignment: forward ? Alignment.centerRight : Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: .5,
              heightFactor: 1,
              child: AnimatedOpacity(
                opacity: _feedbackVisible ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 8,
                      ),
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey(_pulse),
                        tween: Tween(begin: 0, end: 1),
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        builder: (context, amount, child) =>
                            Transform.translate(
                              offset: Offset(
                                _feedbackDirection * (amount - 1) * 18,
                                0,
                              ),
                              child: child,
                            ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              forward
                                  ? Icons.fast_forward_rounded
                                  : Icons.fast_rewind_rounded,
                              color: green,
                              size: 40,
                            ),
                            Text(
                              label,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
