import 'package:flutter/services.dart';

import '../../core/core_api.dart';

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
    this.bufferSeconds = 50,
    this.speed = 1,
    this.quality,
  });

  static const seekSteps = [5, 10, 15, 30];
  static const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
  static const _legacyChannel = OptionalMethodChannel(
    'aniparser/player_settings',
  );

  final bool autoNext;
  final OpeningSkipMode opening;
  final int seekSeconds;
  final int bufferSeconds;
  final double speed;
  final String? quality;

  static Future<PlayerPreferences> read(CoreCall core) async {
    final snapshot = await core('appSettings', {});
    if (snapshot is! RecordData) return const PlayerPreferences();
    if (snapshot['stored'] == false) {
      final legacy = await _legacyChannel.invokeMapMethod<String, Object?>(
        'get',
      );
      final buffer = await VideoBufferPreference.readLegacy();
      if (legacy != null || buffer != null) {
        final previous = fromValues({...?legacy, 'bufferSeconds': buffer});
        final migrated = await update(core, previous.values, ifUnset: true);
        return fromValues(migrated['settings']?['player']);
      }
    }
    return fromValues(snapshot['settings']?['player']);
  }

  static PlayerPreferences fromValues(Map<String, Object?>? values) {
    final step = values?['seekSeconds'];
    final buffer = values?['bufferSeconds'];
    final speed = values?['speed'];
    final quality = values?['quality'];
    return PlayerPreferences(
      autoNext: values?['autoNext'] != false,
      opening: OpeningSkipMode.values.firstWhere(
        (mode) => mode.name == values?['opening'],
        orElse: () => OpeningSkipMode.automatic,
      ),
      seekSeconds: step is int && seekSteps.contains(step) ? step : 10,
      bufferSeconds:
          buffer is int &&
              buffer >= VideoBufferPreference.minSeconds &&
              buffer <= VideoBufferPreference.maxSeconds &&
              buffer % VideoBufferPreference.stepSeconds == 0
          ? buffer
          : 50,
      speed: speed is num && speeds.contains(speed) ? speed.toDouble() : 1,
      quality: quality is String && quality.isNotEmpty ? quality : null,
    );
  }

  PlayerPreferences copyWith({
    bool? autoNext,
    OpeningSkipMode? opening,
    int? seekSeconds,
    int? bufferSeconds,
    double? speed,
    String? quality,
  }) => PlayerPreferences(
    autoNext: autoNext ?? this.autoNext,
    opening: opening ?? this.opening,
    seekSeconds: seekSeconds ?? this.seekSeconds,
    bufferSeconds: bufferSeconds ?? this.bufferSeconds,
    speed: speed ?? this.speed,
    quality: quality ?? this.quality,
  );

  RecordData get values => {
    'autoNext': autoNext,
    'opening': opening.name,
    'seekSeconds': seekSeconds,
    'bufferSeconds': bufferSeconds,
    'speed': speed,
    'quality': quality,
  };

  static Future<RecordData> update(
    CoreCall core,
    RecordData player, {
    bool ifUnset = false,
  }) async => await core('updateAppSettings', {
    'settings': {'player': player},
    if (ifUnset) 'if_unset': true,
  }) as RecordData;

  Future<void> save(CoreCall core, PlayerPreferences previous) async {
    final old = previous.values;
    final patch = Map.fromEntries(
      values.entries.where((entry) => old[entry.key] != entry.value),
    );
    if (patch.isNotEmpty) await update(core, patch);
  }
}

class VideoBufferPreference {
  static const minSeconds = 50;
  static const maxSeconds = 120;
  static const stepSeconds = 10;
  static const _channel = OptionalMethodChannel('aniparser/player_buffer');

  static Future<int?> readLegacy() async =>
      (await _channel.invokeMethod<int>('get'))?.clamp(minSeconds, maxSeconds);

  static Future<void> configure(int seconds) =>
      _channel.invokeMethod<void>('configure', seconds);
}
