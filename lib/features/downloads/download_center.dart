part of 'downloads_page.dart';

class _DownloadCenter extends StatefulWidget {
  const _DownloadCenter(this.queue);
  final DownloadQueue queue;

  @override
  State<_DownloadCenter> createState() => _DownloadCenterState();
}

enum _View { all, queue, files, errors }

enum _Sort { recent, name, size }

class _DownloadCenterState extends State<_DownloadCenter>
    with WidgetsBindingObserver {
  final search = TextEditingController();
  _View view = _View.all;
  _Sort sort = _Sort.recent;
  bool watchedOnly = false;
  bool controlling = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.queue.refreshStorage();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) widget.queue.refreshStorage();
  }

  @override
  void dispose() {
    search.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _bulk(List<DownloadJob> jobs, String action) async {
    setState(() => controlling = true);
    final queue = widget.queue;
    var failures = 0;
    for (final job in jobs) {
      final indices = _targets(job, action);
      if (indices.isEmpty || !job.actionable) continue;
      try {
        await queue.control(
          job,
          action == 'retry' ? 'resume' : action,
          indices: indices,
        );
      } catch (_) {
        failures++;
      }
    }
    if (!mounted) return;
    setState(() => controlling = false);
    if (failures > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Не удалось изменить заданий: $failures')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final queue = widget.queue;
    return FutureBuilder<void>(
      future: queue.ready,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            queue.jobs.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        final files = queue.playable.toList().reversed.toList();
        final active = queue.jobs.where((job) => job.active).toList();
        final errors = queue.jobs.where((job) => job.hasError).length;
        final query = search.text.trim().toLowerCase();
        bool matches(RecordData anime, String player, String voice) =>
            '${titleOf(anime)} $player $voice'.toLowerCase().contains(query);
        final jobs = queue.jobs
            .where(
              (job) =>
                  view != _View.files &&
                  (view != _View.errors || job.hasError) &&
                  matches(job.anime, job.player, job.dubber),
            )
            .toList();
        final groups = <int, List<RecordData>>{};
        final watched = <RecordData>[];
        if (view == _View.all || view == _View.files) {
          for (final file in files) {
            if (!matches(file, file['player'], file['dubber'])) continue;
            if (file['watched'] == true && !queue.inQueue(file))
              watched.add(file);
            if (watchedOnly && file['watched'] != true) continue;
            groups.putIfAbsent(file['anime_id'], () => []).add(file);
          }
        }
        final titles = groups.values.toList();
        if (sort == _Sort.name) {
          titles.sort(
            (a, b) =>
                titleOf(a.first)
                    .toLowerCase()
                    .compareTo(titleOf(b.first).toLowerCase()),
          );
        } else if (sort == _Sort.size) {
          titles.sort((a, b) => _sum(b).compareTo(_sum(a)));
        }
        final empty = files.isEmpty && queue.jobs.isEmpty;
        return RefreshIndicator(
          onRefresh: queue.refreshStorage,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              if (!empty || query.isNotEmpty)
                LayoutBuilder(
                  builder: (context, constraints) {
                    final searchField = TextField(
                      controller: search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        filled: true,
                        isDense: true,
                        fillColor: Theme.of(context).cardColor,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                        hintText:
                            MediaQuery.sizeOf(context).width <
                                MediaQuery.textScalerOf(context).scale(320)
                            ? 'Поиск загрузок'
                            : 'Аниме, озвучка или плеер',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Очистить поиск',
                                icon: const Icon(Icons.close),
                                onPressed: () => setState(search.clear),
                              ),
                      ),
                    );
                    final filters = SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final (mode, label) in [
                            (_View.all, 'Все'),
                            (_View.queue, 'Очередь · ${queue.jobs.length}'),
                            (_View.files, 'На устройстве'),
                            (_View.errors, 'Ошибки · $errors'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                selected: view == mode,
                                showCheckmark: false,
                                label: Text(label),
                                selectedColor: Theme.of(context)
                                    .colorScheme
                                    .primary,
                                labelStyle: view == mode
                                    ? TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onPrimary,
                                        fontWeight: FontWeight.w600,
                                      )
                                    : null,
                                onSelected: (_) => setState(() {
                                  view = mode;
                                  watchedOnly = false;
                                }),
                              ),
                            ),
                        ],
                      ),
                    );
                    final summary = _Summary(queue, files, active);
                    if (constraints.maxWidth >= 660 &&
                        MediaQuery.sizeOf(context).height < 500) {
                      return Row(
                        children: [
                          Expanded(child: summary),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              children: [
                                searchField,
                                const SizedBox(height: 6),
                                filters,
                              ],
                            ),
                          ),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        summary,
                        const SizedBox(height: 12),
                        searchField,
                        const SizedBox(height: 8),
                        Align(alignment: Alignment.centerLeft, child: filters),
                      ],
                    );
                  },
                )
              else
                _Summary(queue, files, active),
              if (queue.storageError case final error?)
                ListTile(
                  title: Text(error),
                  trailing: queue.canRetrySave
                      ? TextButton(
                          onPressed: queue.retrySave,
                          child: const Text('Сохранить снова'),
                        )
                      : null,
                ),
              if (jobs.isNotEmpty) ...[
                _Section(
                  'Задания',
                  jobs.length,
                  action: PopupMenuButton<String>(
                    tooltip: 'Действия с очередью',
                    icon: const Icon(Icons.more_horiz),
                    enabled: !controlling && jobs.any((j) => j.actionable),
                    onSelected: (action) => _bulk(jobs, action),
                    itemBuilder: (_) => [
                      for (final (name, label) in [
                        ('pause', 'Приостановить все'),
                        ('resume', 'Продолжить все'),
                        ('retry', 'Повторить ошибки'),
                      ])
                        PopupMenuItem(
                          value: name,
                          enabled: jobs.any(
                            (j) => j.actionable && _targets(j, name).isNotEmpty,
                          ),
                          child: Text(label),
                        ),
                    ],
                  ),
                ),
                for (final job in jobs)
                  _JobCard(queue, job, key: ObjectKey(job)),
              ],
              if (files.isNotEmpty &&
                  (view == _View.all || view == _View.files)) ...[
                _Section(
                  'Скачано',
                  titles.length,
                  action: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilterChip(
                        label: const Text('Просмотрено'),
                        selected: watchedOnly,
                        onSelected: (value) =>
                            setState(() => watchedOnly = value),
                      ),
                      PopupMenuButton<_Sort>(
                        tooltip: 'Сортировать',
                        icon: const Icon(Icons.sort),
                        initialValue: sort,
                        onSelected: (value) => setState(() => sort = value),
                        itemBuilder: (_) => const [
                          PopupMenuItem(
                            value: _Sort.recent,
                            child: Text('Сначала новые'),
                          ),
                          PopupMenuItem(
                            value: _Sort.name,
                            child: Text('По названию'),
                          ),
                          PopupMenuItem(
                            value: _Sort.size,
                            child: Text('Сначала большие'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (watched.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: queue.deleting
                          ? null
                          : () => _delete(context, queue, watched),
                      icon: const Icon(
                        Icons.cleaning_services_outlined,
                        size: 18,
                      ),
                      label: Text(
                        'Удалить просмотренные · ${fileSize(_sum(watched))}',
                      ),
                    ),
                  ),
                for (final group in titles)
                  _SavedTitle(
                    queue,
                    group,
                    key: ValueKey(group.first['anime_id']),
                  ),
              ],
              if (jobs.isEmpty && groups.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Column(
                    children: [
                      Icon(
                        empty
                            ? Icons.download_for_offline_outlined
                            : Icons.search_off_rounded,
                        size: 42,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        empty
                            ? 'Скачанных серий пока нет'
                            : query.isNotEmpty
                            ? 'Ничего не найдено'
                            : view == _View.errors
                            ? 'Ошибок нет'
                            : watchedOnly
                            ? 'Просмотренных серий пока нет'
                            : view == _View.queue
                            ? 'Очередь пуста'
                            : 'Скачанных серий пока нет',
                      ),
                      if (empty)
                        const Text('Выберите серии в карточке аниме')
                      else
                        TextButton(
                          onPressed: () => setState(() {
                            search.clear();
                            view = _View.all;
                            watchedOnly = false;
                          }),
                          child: const Text('Сбросить фильтры'),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

Set<int> _targets(DownloadJob job, String action) => {
  for (var i = 0; i < job.progress.length; i++)
    if (switch (action) {
      'retry' => job.progress[i].state == 'failed',
      'resume' => job.progress[i].state == 'paused',
      'pause' => const {
        'running',
        'queued',
        'next',
      }.contains(job.progress[i].state),
      _ => !const {'completed', 'cancelled'}.contains(job.progress[i].state),
    })
      i,
};

class _Summary extends StatelessWidget {
  const _Summary(this.queue, this.files, this.active);
  final DownloadQueue queue;
  final List<RecordData> files;
  final List<DownloadJob> active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final free = queue.availableBytes;
    final total = queue.totalBytes;
    final episodes = active.expand((j) => j.progress).toList();
    final totalEpisodes = active.fold<int>(0, (sum, job) => sum + job.total);
    final fraction = totalEpisodes == 0
        ? 0.0
        : active.fold<double>(0, (sum, job) => sum + job.fraction * job.total) /
              totalEpisodes;
    final speed = active.fold<double>(0, (sum, j) => sum + (j.speed ?? 0));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.primary.withValues(alpha: .18)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              scheme.primary.withValues(alpha: .21),
              scheme.surface,
            ),
            Theme.of(context).cardColor,
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (active.isNotEmpty) ...[
            Row(
              children: [
                Icon(
                  Icons.downloading_rounded,
                  color: scheme.primary,
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    speed > 0 ? '${fileSize(speed)}/с' : 'Ожидание данных',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
                Flexible(
                  child: Text(
                    _eta(
                      queueSecondsLeft(episodes),
                      approximate: active.any((j) => j.usesHistory),
                    ),
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: _SmoothProgress(fraction, height: 6)),
                const SizedBox(width: 12),
                Text('${(100 * fraction).floor()}%'),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            runSpacing: 4,
            children: [
              Text(
                '${_series(files.length)} · ${fileSize(_sum(files))}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              if (free != null)
                Text(
                  'Свободно ${fileSize(free)}',
                  style: TextStyle(
                    color: free < 500 * 1048576
                        ? scheme.error
                        : scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          if (active.isEmpty && free != null && total != null && total > 0) ...[
            const SizedBox(height: 10),
            LinearProgressIndicator(
              value: (1 - free / total).clamp(0, 1),
              borderRadius: BorderRadius.circular(6),
            ),
            const SizedBox(height: 6),
            Text(
              'Занято ${fileSize(total - free)} из ${fileSize(total)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.label, this.count, {this.action});
  final String label;
  final int count;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            '$label · $count',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        if (action != null) action!,
      ],
    ),
  );
}
