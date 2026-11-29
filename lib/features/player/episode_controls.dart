import 'package:material_ui/material_ui.dart';

class EpisodeControls extends StatelessWidget {
  const EpisodeControls({
    super.key,
    required this.isPlaying,
    required this.onPrevious,
    required this.onPlayPause,
    required this.onNext,
  });
  final bool isPlaying;
  final VoidCallback? onPrevious;
  final VoidCallback onPlayPause;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Center(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          onPressed: onPrevious,
          tooltip: 'Предыдущая серия',
          icon: const Icon(Icons.skip_previous),
        ),
        IconButton(
          iconSize: 46,
          tooltip: isPlaying ? 'Пауза' : 'Воспроизвести',
          onPressed: onPlayPause,
          icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow),
        ),
        IconButton(
          onPressed: onNext,
          tooltip: 'Следующая серия',
          icon: const Icon(Icons.skip_next),
        ),
      ],
    ),
  );
}
