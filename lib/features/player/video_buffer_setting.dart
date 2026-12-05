import 'package:material_ui/material_ui.dart';

import 'player_preferences.dart';

class VideoBufferSetting extends StatelessWidget {
  const VideoBufferSetting({
    super.key,
    required this.seconds,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final int seconds;
  final ValueChanged<int>? onChanged;
  final ValueChanged<int> onChangeEnd;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      ListTile(
        title: const Text('Буфер видео'),
        trailing: Text('До $seconds с'),
      ),
      Slider(
        value: seconds.toDouble(),
        min: VideoBufferPreference.minSeconds.toDouble(),
        max: VideoBufferPreference.maxSeconds.toDouble(),
        divisions:
            (VideoBufferPreference.maxSeconds -
                VideoBufferPreference.minSeconds) ~/
            VideoBufferPreference.stepSeconds,
        label: '$seconds с',
        semanticFormatterCallback: (value) => 'До ${value.round()} секунд',
        onChanged: onChanged == null
            ? null
            : (value) => onChanged!(value.round()),
        onChangeEnd: (value) => onChangeEnd(value.round()),
      ),
    ],
  );
}
