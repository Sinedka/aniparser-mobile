import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../app/theme.dart';

class PlayerTimeline extends StatelessWidget {
  const PlayerTimeline(
    this.controller, {
    super.key,
    this.pendingPosition,
    this.onScrub,
  });
  final VideoPlayerController controller;
  final Duration? pendingPosition;
  final VoidCallback? onScrub;
  String timeLabel(Duration value) {
    final seconds = (value.inSeconds % 60).toString().padLeft(2, '0');
    return '${value.inMinutes}:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final horizontalInset = math.max(12.0, math.max(insets.left, insets.right));
    final value = controller.value;
    final position = pendingPosition ?? value.position;
    final duration = value.duration.inMilliseconds;
    final buffered = value.buffered.fold(
      0,
      (end, range) => math.max(end, range.end.inMilliseconds),
    );
    double fraction(int milliseconds) =>
        duration == 0 ? 0 : (milliseconds / duration).clamp(0, 1);
    const colors = VideoProgressColors(playedColor: green);
    const timeStyle = TextStyle(
      color: Colors.white,
      fontSize: 16,
      fontWeight: FontWeight.w500,
    );

    return Align(
      alignment: Alignment.bottomCenter,
      child: SafeArea(
        left: false,
        top: false,
        right: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(horizontalInset, 0, horizontalInset, 20),
          child: Row(
            children: [
              Text(timeLabel(position), style: timeStyle),
              const SizedBox(width: 12),
              Expanded(
                child: Listener(
                  onPointerDown: onScrub == null ? null : (_) => onScrub!(),
                  child: VideoScrubber(
                    controller: controller,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Stack(
                        fit: StackFit.passthrough,
                        children: [
                          LinearProgressIndicator(
                            value: fraction(buffered),
                            color: colors.bufferedColor,
                            backgroundColor: colors.backgroundColor,
                            minHeight: 6,
                          ),
                          LinearProgressIndicator(
                            value: fraction(position.inMilliseconds),
                            color: colors.playedColor,
                            backgroundColor: Colors.transparent,
                            minHeight: 6,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(timeLabel(value.duration), style: timeStyle),
            ],
          ),
        ),
      ),
    );
  }
}
