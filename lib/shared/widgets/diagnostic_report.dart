import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';

/// Only UI labels and classified failures are allowed in a clipboard report.
/// In particular media URLs, IPC payloads and private file paths stay local.
String diagnosticReport({
  required String operation,
  required RecordData anime,
  required String episode,
  required String player,
  required String dubber,
  required String reason,
  String? quality,
  String? appVersion,
  int? sdk,
  int? status,
  Duration? position,
  double? fraction,
  int? attempts,
  bool local = false,
}) {
  String label(Object? value) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty) return 'нет данных';
    if (RegExp(r'://|[?&][^ ]+=|^/|[\r\n]|[A-Za-z]:\\').hasMatch(text)) {
      return 'скрыто';
    }
    return text.length > 180 ? '${text.substring(0, 180)}…' : text;
  }

  return [
    'AniParser · $operation',
    'Время: ${DateTime.now().toUtc().toIso8601String()}',
    if (appVersion != null) 'Версия: ${label(appVersion)}',
    if (sdk != null) 'Android API: $sdk',
    'Аниме: ${label(anime['title'])}',
    if (anime['anime_id'] case final int id) 'ID: $id',
    'Серия: ${label(episode)}',
    'Плеер: ${label(player)}',
    'Озвучка: ${label(dubber)}',
    'Качество: ${label(quality)}',
    if (local) 'Воспроизведение с устройства',
    if (position != null) 'Позиция: ${position.inSeconds} с',
    if (fraction != null && fraction.isFinite)
      'Прогресс: ${(fraction.clamp(0, 1) * 100).round()}%',
    if (attempts != null) 'Автоповторы: $attempts',
    if (status != null && status >= 400 && status < 600) 'HTTP: $status',
    'Ошибка: ${label(reason)}',
  ].join('\n');
}

Future<void> copyReport(BuildContext context, String report) async {
  String message;
  try {
    await Clipboard.setData(ClipboardData(text: report));
    message = 'Отчёт скопирован';
  } catch (_) {
    message = 'Нет доступа к буферу обмена';
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}
