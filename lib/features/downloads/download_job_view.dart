part of 'downloads_page.dart';

String _addedAt(DateTime time) {
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(time.day)}.${two(time.month)}.${time.year} · ${two(time.hour)}:${two(time.minute)}';
}

String _reason(DownloadJob job, [EpisodeProgress? episode]) =>
    job.localError ??
    failureMessage(
      episode?.error ?? job.error,
      'Загрузка прервана. Нажмите «Продолжить».',
      status: episode?.httpStatus ?? job.httpStatus,
    );

String _state(DownloadJob job) => job.reconnecting
    ? 'Восстановление связи с ядром'
    : switch (job.state) {
        'queued' => 'В очереди',
        'waiting' => 'Ожидание сети',
        'paused' => 'На паузе',
        'running' => 'Скачивается',
        'completed' => 'Скачано',
        'cancelled' => 'Отменено',
        _ => 'Ошибка загрузки',
      };

String _stateOf(String state) => switch (state) {
  'completed' => 'Скачана',
  'queued' => 'В очереди',
  'running' => 'Скачивается',
  'next' => 'Следующая',
  'paused' => 'На паузе',
  'failed' => 'Ошибка',
  'cancelled' => 'Отменена',
  _ => 'Нет данных',
};

class _JobCard extends StatelessWidget {
  const _JobCard(this.queue, this.job, {super.key});
  final DownloadQueue queue;
  final DownloadJob job;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final iconColor = job.hasError
        ? colors.error
        : job.paused
        ? colors.onSurfaceVariant
        : colors.primary;
    final running = <String>[
      for (var i = 0; i < job.progress.length; i++)
        if (job.progress[i].state == 'running') job.episodes[i],
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => _JobDetails(queue, job)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (job.anime['anime_id'] is int) ...[
                    SizedBox(width: 48, child: AnimeCover(job.anime)),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${titleOf(job.anime)} · ${job.dubber}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${job.player} · ${job.sequential ? 'Приоритет по порядку' : 'Параллельно'}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _state(job),
                      style: TextStyle(
                        color: iconColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text('${job.completed} из ${job.total}'),
                ],
              ),
              const SizedBox(height: 6),
              if (job.active)
                _ProgressBar(
                  job.fraction,
                  job.speed,
                  job.secondsLeft,
                  approximate: job.usesHistory,
                )
              else
                LinearProgressIndicator(value: job.fraction),
              if (running.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'В работе: ${running.join(', ')}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (job.state == 'failed')
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _reason(job),
                    style: TextStyle(color: colors.error),
                  ),
                ),
              if (job.active && job.hasError)
                const Text('Есть ошибки. Откройте список серий.'),
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    icon: Icon(
                      job.active
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 19,
                    ),
                    onPressed: job.controlling || job.active && !job.actionable
                        ? null
                        : () => _act(
                            context,
                            queue,
                            job,
                            job.active ? 'pause' : 'resume',
                          ),
                    label: Text(job.active ? 'Пауза' : 'Продолжить'),
                  ),
                  if (job.actionable)
                    TextButton.icon(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () => _act(context, queue, job, 'cancel'),
                      label: const Text('Отменить'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JobDetails extends StatefulWidget {
  const _JobDetails(this.queue, this.job);
  final DownloadQueue queue;
  final DownloadJob job;

  @override
  State<_JobDetails> createState() => _JobDetailsState();
}

class _JobDetailsState extends State<_JobDetails> {
  DownloadJob get job => widget.job;
  DownloadQueue get queue => widget.queue;
  final selected = <int>{};
  bool selecting = false;
  String filter = 'all';

  Future<void> apply(String action, Set<int> indices) async {
    if (action == 'cancel' &&
        !await _confirm(
          context,
          'Отменить выбранные загрузки?',
          indices.length > 10
              ? 'Выбрано серий: ${indices.length}. Частичные файлы будут удалены.'
              : 'Серии: ${indices.map((i) => job.episodes[i]).join(', ')}. Частичные файлы будут удалены.',
          'Отменить загрузки',
        ))
      return;
    if (!mounted) return;
    try {
      await queue.control(job, action, indices: indices);
      if (mounted)
        setState(() {
          selecting = false;
          selected.clear();
        });
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              failureMessage(error, 'Не удалось изменить очередь.'),
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: queue,
    builder: (context, _) {
      final order = [
        for (var i = 0; i < job.episodes.length; i++)
          if (filter == 'all' ||
              job.progress[i].state == filter ||
              filter == 'queued' && job.progress[i].state == 'next')
            i,
      ];
      int rank(int i) => switch (job.progress[i].state) {
        'running' => 0,
        'next' => 1,
        'failed' => 2,
        'queued' => 3,
        'paused' => 4,
        'completed' => 5,
        _ => 6,
      };
      if (!selecting)
        order.sort((a, b) {
          final v = rank(a).compareTo(rank(b));
          return v == 0 ? a.compareTo(b) : v;
        });
      final available = order.toSet().intersection(_targets(job, 'cancel'));
      final chosen = available.intersection(selected);
      final pause = chosen.intersection(_targets(job, 'pause'));
      final resume = chosen.difference(pause);
      final actionsEnabled = job.actionable && queue.jobs.contains(job);
      return Scaffold(
        appBar: AppBar(
          title: Text(
            selecting ? 'Выбрано: ${chosen.length}' : titleOf(job.anime),
          ),
          actions: [
            if (selecting)
              IconButton(
                tooltip: 'Выбрать все',
                icon: const Icon(Icons.select_all),
                onPressed: () => setState(() {
                  selected.clear();
                  if (chosen.length != available.length)
                    selected.addAll(available);
                }),
              ),
            if (selecting || job.journal != null && available.isNotEmpty)
              IconButton(
                tooltip: selecting ? 'Завершить выбор' : 'Выбрать серии',
                icon: Icon(selecting ? Icons.close : Icons.checklist_rounded),
                onPressed: () => setState(() {
                  selecting = !selecting;
                  selected.clear();
                }),
              ),
          ],
        ),
        bottomNavigationBar: selecting
            ? SafeArea(
                child: Wrap(
                  alignment: WrapAlignment.spaceEvenly,
                  children: [
                    TextButton.icon(
                      onPressed: actionsEnabled && pause.isNotEmpty
                          ? () => apply('pause', pause)
                          : null,
                      icon: const Icon(Icons.pause),
                      label: const Text('Пауза'),
                    ),
                    TextButton.icon(
                      onPressed: actionsEnabled && resume.isNotEmpty
                          ? () => apply('resume', resume)
                          : null,
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Продолжить'),
                    ),
                    IconButton(
                      tooltip: 'Отменить выбранные',
                      onPressed: actionsEnabled && chosen.isNotEmpty
                          ? () => apply('cancel', chosen)
                          : null,
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ],
                ),
              )
            : null,
        body: SafeArea(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            itemCount: order.length + 1,
            itemBuilder: (context, index) {
              if (index == 0)
                return Padding(
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${job.player} · ${job.dubber}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '${_state(job)} · ${job.completed} из ${job.total} · ${job.sequential ? 'Приоритет по порядку' : 'Параллельно'}',
                      ),
                      const SizedBox(height: 6),
                      if (job.active)
                        _ProgressBar(
                          job.fraction,
                          job.speed,
                          job.secondsLeft,
                          approximate: job.usesHistory,
                        ),
                      if (job.episodes.length > 1)
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final (mode, label) in [
                                ('all', 'Все'),
                                ('running', 'Активные'),
                                ('queued', 'В очереди'),
                                ('paused', 'На паузе'),
                                ('failed', 'Ошибки'),
                                ('completed', 'Готовые'),
                              ])
                                if (mode == 'all' ||
                                    filter == mode ||
                                    job.progress.any(
                                      (p) =>
                                          p.state == mode ||
                                          mode == 'queued' && p.state == 'next',
                                    ))
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: ChoiceChip(
                                      label: Text(label),
                                      selected: filter == mode,
                                      showCheckmark: false,
                                      onSelected: (_) => setState(() {
                                        filter = mode;
                                        selected.clear();
                                      }),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      if (order.isEmpty) const Text('В этой группе нет серий'),
                      if (job.attempts > 0)
                        Text('Повторных попыток: ${job.attempts}'),
                      if (job.hasError) Text(_reason(job)),
                      Text(
                        'Добавлено ${_addedAt(job.createdAt)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                );
              final i = order[index - 1];
              if (!selecting)
                return _EpisodeTile(queue, job, i, key: ValueKey(i));
              return CheckboxListTile(
                value: chosen.contains(i),
                title: Text('Серия ${job.episodes[i]}'),
                subtitle: Text(_stateOf(job.progress[i].state)),
                onChanged: !available.contains(i)
                    ? null
                    : (value) => setState(() {
                        if (value == true) {
                          selected.add(i);
                        } else {
                          selected.remove(i);
                        }
                      }),
              );
            },
          ),
        ),
      );
    },
  );
}

class _EpisodeTile extends StatelessWidget {
  const _EpisodeTile(this.queue, this.job, this.index, {super.key});
  final DownloadQueue queue;
  final DownloadJob job;
  final int index;

  @override
  Widget build(BuildContext context) {
    final episode = job.progress[index];
    final state = episode.state;
    final colors = Theme.of(context).colorScheme;
    final done = state == 'completed';
    final failed = state == 'failed';
    final paused = state == 'paused';
    final live = state == 'running';
    final waiting = job.state == 'waiting' && state == 'queued';
    final label = waiting ? 'Ожидание сети' : _stateOf(state);
    final number = job.episodes[index];
    final color = failed
        ? colors.error
        : done || live || state == 'next'
        ? colors.primary
        : colors.onSurfaceVariant;
    final saved = done
        ? queue
              .forAnime(job.anime['anime_id'] as int? ?? 0)
              .where(
                (item) =>
                    item['episode'] == number &&
                    item['player'] == job.player &&
                    item['dubber'] == job.dubber,
              )
              .firstOrNull
        : null;
    final detail = [
      if (live && job.lead == index) 'Приоритет',
      if (episode.quality?.isNotEmpty == true) episode.quality!,
      if (episode.duration case final double seconds when seconds > 0)
        '${seconds ~/ 60} мин ${seconds.toInt() % 60} с',
      if (paused && episode.fraction != null)
        '${(episode.fraction! * 100).round()}%',
      if (done && saved?['size'] is int)
        fileSize(saved!['size'] as int)
      else if (episode.totalBytes != null)
        '${episode.bytes == null ? '' : '${fileSize(episode.bytes)} из '}≈${fileSize(episode.totalBytes)}'
      else if (episode.bytes != null)
        fileSize(episode.bytes),
    ];
    final actionable = job.actionable && !done && state != 'cancelled';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Серия $number',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (done)
                  Icon(
                    Icons.check_circle_outline_rounded,
                    color: color,
                    size: 18,
                  ),
                const SizedBox(width: 6),
                Text(label, style: TextStyle(color: color)),
              ],
            ),
            if (detail.isNotEmpty) Text(detail.join(' · ')),
            if (live && job.active)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _ProgressBar(
                  episode.fraction,
                  episode.bytesPerSecond,
                  episode.secondsLeft,
                  approximate: episode.fromHistory,
                ),
              ),
            if (failed) ...[
              const SizedBox(height: 6),
              Text(
                _reason(job, episode),
                style: TextStyle(color: colors.error),
              ),
              TextButton.icon(
                onPressed: () => copyReport(
                  context,
                  diagnosticReport(
                    operation: 'Загрузка',
                    anime: job.anime,
                    episode: number,
                    player: job.player,
                    dubber: job.dubber,
                    reason: _reason(job, episode),
                    quality: episode.quality,
                    appVersion: queue.appVersion,
                    sdk: queue.sdk,
                    status: episode.httpStatus ?? job.httpStatus,
                    fraction: episode.fraction,
                    attempts: job.attempts,
                  ),
                ),
                icon: const Icon(Icons.copy_rounded, size: 17),
                label: const Text('Скопировать отчёт'),
              ),
            ],
            if (actionable)
              Wrap(
                spacing: 6,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    onPressed: () => _act(
                      context,
                      queue,
                      job,
                      paused || failed ? 'resume' : 'pause',
                      index,
                    ),
                    icon: Icon(
                      paused || failed
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                      size: 17,
                    ),
                    label: Text(
                      failed
                          ? 'Повторить'
                          : paused
                          ? 'Продолжить'
                          : 'Пауза',
                    ),
                  ),
                  if (!live && state != 'next')
                    Tooltip(
                      message: 'Скачать следующей',
                      child: TextButton.icon(
                        onPressed: () =>
                            _act(context, queue, job, 'next', index),
                        icon: const Icon(
                          Icons.vertical_align_top_rounded,
                          size: 17,
                        ),
                        label: const Text('Следующей'),
                      ),
                    ),
                  IconButton(
                    tooltip: 'Отменить серию',
                    onPressed: () => _act(context, queue, job, 'cancel', index),
                    icon: const Icon(Icons.close_rounded, size: 20),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
