import 'dart:convert' show utf8;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/offline_mode.dart';
import '../../core/core_api.dart';
import '../../core/failure_message.dart';
import '../../shared/anime_record.dart';
import '../../shared/widgets/diagnostic_report.dart';
import '../../shared/widgets/page_header.dart';

import '../../shared/widgets/anime_cover.dart';
import '../player/playback_sources.dart';
import '../player/player_route.dart';
import 'download_queue.dart';
import 'episode_download_selection.dart';

part 'download_center.dart';
part 'saved_title.dart';
part 'offline_library.dart';
part 'video_export.dart';
part 'download_job_view.dart';

class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key, this.selection});

  final DownloadSelection? selection;

  @override
  Widget build(BuildContext context) {
    final queue = DownloadScope.of(context)!;
    final selection = this.selection;
    final downloads = _DownloadCenter(queue);
    if (selection == null) {
      return Scaffold(
        appBar: const PageHeader('Загрузки'),
        body: SafeArea(child: downloads),
      );
    }
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Загрузки'),
          bottom: TabBar(
            isScrollable:
                MediaQuery.sizeOf(context).width <
                MediaQuery.textScalerOf(context).scale(315),
            tabAlignment:
                MediaQuery.sizeOf(context).width <
                    MediaQuery.textScalerOf(context).scale(315)
                ? TabAlignment.center
                : TabAlignment.fill,
            labelPadding: const EdgeInsets.symmetric(horizontal: 8),
            tabs: const [
              Tab(text: 'Выбор серий'),
              Tab(text: 'Очередь и файлы'),
            ],
          ),
        ),
        body: SafeArea(
          child: TabBarView(
            children: [EpisodeDownloadSelection(selection), downloads],
          ),
        ),
      ),
    );
  }
}

String _eta(double? value, {bool approximate = false}) {
  if (value == null || !value.isFinite) return 'Расчёт времени…';
  final prefix = approximate ? 'Осталось ≈' : 'Осталось ';
  final seconds = value.ceil();
  if (seconds < 60) return '$prefix$seconds с';
  if (seconds < 3600) return '${prefix}${seconds ~/ 60} мин ${seconds % 60} с';
  return '${prefix}${seconds ~/ 3600} ч ${seconds ~/ 60 % 60} мин';
}

class _ProgressBar extends StatelessWidget {
  const _ProgressBar(
    this.fraction,
    this.speed,
    this.secondsLeft, {
    this.approximate = false,
  });
  final bool approximate;

  final double? fraction, speed, secondsLeft;

  @override
  Widget build(BuildContext context) {
    final percent = fraction == null
        ? 'Загрузка'
        : '${(fraction! * 100).round()}%';
    final rate = speed == null
        ? 'Скорость уточняется'
        : speed! >= 1048576
        ? '${(speed! / 1048576).toStringAsFixed(1)} МБ/с'
        : '${(speed! / 1024).round()} КБ/с';
    final eta = _eta(secondsLeft, approximate: approximate);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$percent · $rate · $eta'),
        const SizedBox(height: 4),
        _SmoothProgress(fraction),
      ],
    );
  }
}

String fileSize(num? bytes) {
  if (bytes == null || !bytes.isFinite || bytes < 0) return '—';
  if (bytes == 0) return '0 Б';
  const units = ['Б', 'КБ', 'МБ', 'ГБ', 'ТБ'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(unit == 0 ? 0 : 1)} ${units[unit]}';
}

int _sum(Iterable<RecordData> files) =>
    files.fold(0, (total, file) => total + (file['size'] as int? ?? 0));

String _series(int count) {
  final last = count % 10;
  if (count % 100 < 11 || count % 100 > 14) {
    if (last == 1) return '$count серия';
    if (last >= 2 && last <= 4) return '$count серии';
  }
  return '$count серий';
}

Future<bool> _confirm(
  BuildContext context,
  String title,
  String detail,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(detail)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Назад'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

Future<void> _act(
  BuildContext context,
  DownloadQueue queue,
  DownloadJob job,
  String action, [
  int? index,
]) async {
  if (action == 'cancel') {
    final target = index == null
        ? titleOf(job.anime)
        : 'Серия ${job.episodes[index]}';
    if (!await _confirm(
      context,
      'Отменить загрузку?',
      '$target\nЧастично скачанные файлы будут удалены. Готовые серии останутся.',
      'Отменить загрузку',
    ))
      return;
  }
  try {
    if (job.state == 'failed' && action == 'resume' && index == null) {
      await queue.enqueue(
        job.anime,
        job.player,
        job.dubber,
        job.episodes,
        replacing: job,
      );
    } else {
      await queue.control(job, action, index: index);
    }
  } catch (error) {
    if (context.mounted)
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            failureMessage(
              error,
              'Не удалось изменить очередь. Повторите попытку.',
            ),
          ),
        ),
      );
  }
}

Future<void> _delete(
  BuildContext context,
  DownloadQueue queue,
  List<RecordData> items,
) async {
  if (queue.deleting || items.isEmpty) return;
  final names = items
      .map(
        (item) =>
            '${titleOf(item)} · Серия ${item['episode']} · ${item['dubber']}',
      )
      .join('\n');
  if (!await _confirm(
    context,
    'Удалить с устройства?',
    '${_series(items.length)} · ${fileSize(_sum(items))}\n\n$names\n\nИстория просмотра сохранится.',
    'Удалить',
  ))
    return;
  String result;
  try {
    final count = await queue.deleteFiles(items);
    result = 'Удалено серий: $count из ${items.length}';
  } catch (failure) {
    result = failureMessage(
      failure,
      'Не удалось удалить часть файлов. Проверьте список загрузок.',
    );
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result)));
  }
}

class _SmoothProgress extends StatelessWidget {
  const _SmoothProgress(this.value, {this.height = 4});
  final double? value;
  final double height;

  @override
  Widget build(BuildContext context) {
    final target = value;
    final instant = MediaQuery.disableAnimationsOf(context);
    Widget track(double? v) => LinearProgressIndicator(
      value: v,
      minHeight: height,
      borderRadius: BorderRadius.circular(height),
      backgroundColor: Theme.of(context).colorScheme.onSurface
          .withValues(alpha: .14),
    );
    if (target == null || instant) return track(target);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: target, end: target),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => track(v),
    );
  }
}
