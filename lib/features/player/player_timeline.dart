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
  Widget build(BuildContext context) => Align(
    alignment: Alignment.bottomCenter,
    child: SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          children: [
            Text(timeLabel(controller.value.position)),
            const SizedBox(width: 8),
            Expanded(
              child: VideoProgressIndicator(
                controller,
                allowScrubbing: true,
                colors: const VideoProgressColors(playedColor: green),
              ),
            ),
            const SizedBox(width: 8),
            Text(timeLabel(controller.value.duration)),
          ],
        ),
      ),
    ),
  );
}
