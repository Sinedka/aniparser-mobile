import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

const playerControlBackground = Color(0x70000000);

class EpisodeControls extends StatelessWidget {
  const EpisodeControls({
    super.key,
    required this.isPlaying,
    required this.isLoading,
    required this.showEpisodeNavigation,
    required this.onPrevious,
    required this.onPlayPause,
    required this.onNext,
  });
  final bool isPlaying;
  final bool isLoading;
  final bool showEpisodeNavigation;
  final VoidCallback? onPrevious;
  final VoidCallback onPlayPause;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) => Center(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: ((MediaQuery.sizeOf(context).width - 184) / 2).clamp(0.0, 32.0),
      children: [
        if (showEpisodeNavigation)
          _ControlCircle(
            size: 56,
            child: IconButton(
              onPressed: onPrevious,
              tooltip: 'Предыдущая серия',
              color: Colors.white,
              disabledColor: Colors.white38,
              iconSize: 28,
              icon: const Icon(Icons.skip_previous),
            ),
          ),
        _ControlCircle(
          size: 72,
          child: isLoading
              ? const Center(
                  child: SizedBox.square(
                    dimension: 30,
                    child: CircularProgressIndicator(
                      color: green,
                      strokeWidth: 3,
                      semanticsLabel: 'Загрузка видео',
                    ),
                  ),
                )
              : IconButton(
                  iconSize: 40,
                  color: Colors.white,
                  tooltip: isPlaying ? 'Пауза' : 'Воспроизвести',
                  onPressed: onPlayPause,
                  icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow),
                ),
        ),
        if (showEpisodeNavigation)
          _ControlCircle(
            size: 56,
            child: IconButton(
              onPressed: onNext,
              tooltip: 'Следующая серия',
              color: Colors.white,
              disabledColor: Colors.white38,
              iconSize: 28,
              icon: const Icon(Icons.skip_next),
            ),
          ),
      ],
    ),
  );
}

class _ControlCircle extends StatelessWidget {
  const _ControlCircle({required this.size, required this.child});

  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: playerControlBackground,
    shape: const CircleBorder(),
    clipBehavior: Clip.antiAlias,
    child: SizedBox.square(dimension: size, child: child),
  );
}
