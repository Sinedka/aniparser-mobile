import 'dart:io';

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../core/failure_message.dart';

const _channel = OptionalMethodChannel('aniparser/playback_tools');

Future<T?> playbackTool<T>(
  String method,
  String uri, [
  Map<String, Object> args = const {},
]) async {
  try {
    return await _channel
        .invokeMethod<T>(method, {'uri': uri, ...args})
        .timeout(const Duration(seconds: 5));
  } on Exception {
    return null;
  }
}

String clockLabel(Duration value) =>
    '${value.inMinutes}:${(value.inSeconds % 60).toString().padLeft(2, '0')}';

typedef Chapter = ({Duration start, Duration end, String label});
List<Chapter> chaptersOf(Object? skips, Duration duration) {
  final chapters = <Chapter>[];
  if (skips is! Map) return chapters;
  for (final name in ['opening', 'ending']) {
    final data = skips[name];
    if (data is! Map) continue;
    final start = double.tryParse('${data['time']}');
    final length = double.tryParse('${data['length']}');
    if (start == null ||
        length == null ||
        !start.isFinite ||
        !length.isFinite ||
        start < 0 ||
        length <= 0 ||
        start + length > 86400)
      continue;
    final from = Duration(milliseconds: (start * 1000).round());
    final to = Duration(milliseconds: ((start + length) * 1000).round());
    if (from < duration && to > from)
      chapters.add((
        start: from,
        end: to > duration ? duration : to,
        label: name == 'opening' ? 'Опенинг' : 'Эндинг',
      ));
  }
  return chapters;
}

class PlaybackStats extends StatefulWidget {
  const PlaybackStats(this.controller, {super.key, this.compact = false});
  final VideoPlayerController controller;
  final bool compact;
  @override
  State<PlaybackStats> createState() => _PlaybackStatsState();
}

class _PlaybackStatsState extends State<PlaybackStats> {
  late final Timer timer;
  Map data = const {};
  bool busy = false;
  int samples = 0;
  @override
  void initState() {
    super.initState();
    sample();
    timer = Timer.periodic(const Duration(seconds: 1), (_) => sample());
  }

  Future<void> sample() async {
    if (busy) return;
    busy = true;
    final value = await playbackTool<Map>(
      'stats',
      widget.controller.dataSource,
    );
    busy = false;
    if (mounted && value != null)
      setState(() {
        data = value;
        samples++;
      });
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.controller.value;
    final rate = data['rate'] as int?;
    final speed = rate == null || samples < 2
        ? '—'
        : rate < 1048576
        ? '${(rate / 1024).round()} КБ/с'
        : '${(rate / 1048576).toStringAsFixed(1)} МБ/с';
    if (widget.compact)
      return IgnorePointer(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.only(top: 116),
            child: samples < 3 || rate == null
                ? const SizedBox.shrink()
                : Material(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      child: Text(
                        speed,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
          ),
        ),
      );
    String positive(String key, String unit, {num divisor = 1}) {
      final n = data[key] as num?;
      return n == null || n <= 0
          ? '—'
          : '${(n / divisor).toStringAsFixed(2)} $unit';
    }

    final buffer = data['buffer'] as int?;
    final rows = {
      'Разрешение':
          '${data['width'] ?? v.size.width.round()} × ${data['height'] ?? v.size.height.round()}',
      'Кодек': data['codec'] ?? '—',
      'Частота кадров': positive('fps', 'FPS'),
      'Битрейт видео': positive('bitrate', 'Мбит/с', divisor: 1000000),
      'В буфере': buffer == null
          ? '—'
          : '${(buffer / 1000).toStringAsFixed(1)} с',
      'Скорость загрузки': speed,
      'Пропущено кадров': '${data['dropped'] ?? '—'}',
    };
    return Column(
      children: [
        for (final entry in rows.entries)
          ListTile(
            dense: true,
            title: Text(entry.key),
            subtitle: Text(entry.value.toString()),
          ),
      ],
    );
  }
}

class ControlTransition extends StatelessWidget {
  const ControlTransition({
    super.key,
    required this.visible,
    required this.child,
  });
  final bool visible;
  final Widget child;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !visible,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: visible ? 1 : 0),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 170),
      curve: Curves.easeOutCubic,
      builder: (_, value, content) => value == 0
          ? const SizedBox.shrink()
          : Opacity(
              opacity: value,
              child: Transform.scale(
                scale: .975 + .025 * value,
                child: content,
              ),
            ),
      child: child,
    ),
  );
}

bool recoverablePlaybackError(Object? error) {
  if (error is TimeoutException || error is SocketException) return true;
  if (error is CoreFailure &&
      (error.status == 408 ||
          error.status == 429 ||
          (error.status ?? 0) >= 500))
    return true;
  final message = error.toString().toLowerCase();
  return [
    'network_connection',
    'network_timeout',
    'connection reset',
    'connection refused',
    'failed host lookup',
    'timed out',
    'socketexception',
    'error_code_io_unspecified',
    'unknownhostexception',
  ].any(message.contains);
}
