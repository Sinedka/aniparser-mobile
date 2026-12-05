import 'package:flutter/services.dart';

enum OpeningSkipMode {
  automatic('Автоматически'),
  manual('Только по кнопке'),
  disabled('Выключен');

  const OpeningSkipMode(this.label);
  final String label;
}

class PlayerPreferences {
  const PlayerPreferences({
    this.autoNext = true,
    this.opening = OpeningSkipMode.automatic,
    this.seekSeconds = 10,
  });

  static const seekSteps = [5, 10, 15, 30];
  static const _channel = OptionalMethodChannel('aniparser/player_settings');

  final bool autoNext;
  final OpeningSkipMode opening;
  final int seekSeconds;

  static Future<PlayerPreferences> read() async {
    final values = await _channel.invokeMapMethod<String, Object?>('get');
    final step = values?['seekSeconds'];
    return PlayerPreferences(
      autoNext: values?['autoNext'] != false,
      opening: OpeningSkipMode.values.firstWhere(
        (mode) => mode.name == values?['opening'],
        orElse: () => OpeningSkipMode.automatic,
      ),
      seekSeconds: step is int && seekSteps.contains(step) ? step : 10,
    );
  }

  PlayerPreferences copyWith({
    bool? autoNext,
    OpeningSkipMode? opening,
    int? seekSeconds,
  }) => PlayerPreferences(
    autoNext: autoNext ?? this.autoNext,
    opening: opening ?? this.opening,
    seekSeconds: seekSeconds ?? this.seekSeconds,
  );

  Future<void> save() => _channel.invokeMethod<void>('set', {
    'autoNext': autoNext,
    'opening': opening.name,
    'seekSeconds': seekSeconds,
  });
}
