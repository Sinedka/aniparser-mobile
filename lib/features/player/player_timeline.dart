import 'dart:math' as math;

// VideoProgressIndicator reads the theme from Flutter's legacy Material library.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as flutter;
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../app/theme.dart';

class PlayerTimeline extends StatelessWidget {
  const PlayerTimeline(this.controller, {super.key});
  final VideoPlayerController controller;
  String timeLabel(Duration value) {
    final seconds = (value.inSeconds % 60).toString().padLeft(2, '0');
    return '${value.inMinutes}:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final horizontalInset = math.max(12.0, math.max(insets.left, insets.right));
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
              Text(timeLabel(controller.value.position), style: timeStyle),
              const SizedBox(width: 12),
              Expanded(
                child: flutter.ProgressIndicatorTheme(
                  data: const flutter.ProgressIndicatorThemeData(
                    linearMinHeight: 6,
                  ),
                  child: VideoProgressIndicator(
                    controller,
                    allowScrubbing: true,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    colors: const VideoProgressColors(playedColor: green),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(timeLabel(controller.value.duration), style: timeStyle),
            ],
          ),
        ),
      ),
    );
  }
}
