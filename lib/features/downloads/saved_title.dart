part of 'downloads_page.dart';

class _SavedTitle extends StatefulWidget {
  const _SavedTitle(this.queue, this.items, {super.key});
  final DownloadQueue queue;
  final List<RecordData> items;
  @override
  State<_SavedTitle> createState() => _SavedTitleState();
}

class _SavedTitleState extends State<_SavedTitle> {
  final selection = <String>{};
  bool selecting = false;

  void toggle(RecordData item) {
    final path = item['path'] as String;
    setState(() {
      if (!selection.add(path)) selection.remove(path);
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final queue = widget.queue;
    final chosen = items
        .where((item) => selection.contains(item['path']))
        .toList();
    final first = items.first;
    final removable = items.where((item) => !queue.inQueue(item)).toList();
    final sorted = [...items]
      ..sort(
        (a, b) => compareEpisodeNumbers(
          a['episode'] as String,
          b['episode'] as String,
        ),
      );
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        leading: SizedBox(
          width: 44,
          child: AnimeCover(first, lookupDownloaded: true),
        ),
        title: Text(
          titleOf(first),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Серия ${first['episode']} · ${first['dubber']}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              '${_series(items.length)} · ${fileSize(_sum(items))}',
              style: TextStyle(color: Theme.of(context).colorScheme.primary),
            ),
          ],
        ),
        onExpansionChanged: (expanded) {
          if (!expanded)
            setState(() {
              selection.clear();
              selecting = false;
            });
        },
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton.icon(
                  icon: Icon(selecting ? Icons.close : Icons.checklist_rounded),
                  label: Text(selecting ? 'Готово' : 'Выбрать серии'),
                  onPressed: () => setState(() {
                    selection.clear();
                    selecting = !selecting;
                  }),
                ),
                if (!selecting || chosen.isNotEmpty)
                  TextButton.icon(
                    icon: const Icon(Icons.drive_file_move_outline),
                    label: Text(
                      selecting
                          ? 'Экспорт (${chosen.length})'
                          : items.length == 1
                          ? 'Экспорт'
                          : 'Экспорт всех',
                    ),
                    onPressed: queue.deleting
                        ? null
                        : () => _exportVideos(
                            context,
                            selecting
                                ? sorted
                                      .where(
                                        (item) =>
                                            selection.contains(item['path']),
                                      )
                                      .toList()
                                : sorted,
                          ),
                  ),
                if (selecting) ...[
                  TextButton(
                    onPressed: () => setState(() {
                      selection.clear();
                      if (chosen.length != items.length)
                        selection.addAll(
                          items.map((item) => item['path'] as String),
                        );
                    }),
                    child: Text(
                      chosen.length == items.length
                          ? 'Снять выбор'
                          : 'Выбрать все',
                    ),
                  ),
                  if (chosen.isNotEmpty) ...[
                    Text(
                      '${_series(chosen.length)} · ${fileSize(_sum(chosen))}',
                    ),
                    IconButton(
                      tooltip: chosen.every((e) => e['watched'] == true)
                          ? 'Отметить непросмотренными'
                          : 'Отметить просмотренными',
                      icon: Icon(
                        chosen.every((e) => e['watched'] == true)
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                      onPressed: queue.deleting
                          ? null
                          : () {
                              queue.setWatched(
                                chosen,
                                !chosen.every((e) => e['watched'] == true),
                              );
                              setState(() {
                                selection.clear();
                                selecting = false;
                              });
                            },
                    ),
                    IconButton(
                      tooltip: 'Удалить выбранные',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: queue.deleting || chosen.any(queue.inQueue)
                          ? null
                          : () async {
                              await _delete(context, queue, chosen);
                              if (mounted)
                                setState(
                                  () => selection.removeWhere(
                                    (path) => !queue.saved.containsKey(path),
                                  ),
                                );
                            },
                    ),
                  ],
                ],
              ],
            ),
          ),
          for (final item in sorted)
            ListTile(
              selected: selection.contains(item['path']),
              onLongPress: () {
                selecting = true;
                toggle(item);
              },
              leading: selecting
                  ? Checkbox(
                      value: selection.contains(item['path']),
                      onChanged: (_) => toggle(item),
                    )
                  : Icon(
                      item['watched'] == true
                          ? Icons.check_circle_outline
                          : Icons.play_circle_outline_rounded,
                    ),
              title: Text('Серия ${item['episode']}'),
              subtitle: Text(
                [
                  item['player'],
                  item['dubber'],
                  if (item['quality'] != null) item['quality'],
                  fileSize(item['size'] as int?),
                ].join(' · '),
              ),
              trailing: selecting
                  ? null
                  : PopupMenuButton<String>(
                      tooltip: 'Действия с серией ${item['episode']}',
                      onSelected: (action) {
                        if (action == 'export') {
                          _exportVideos(context, [item]);
                        } else if (action == 'delete') {
                          _delete(context, queue, [item]);
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'export',
                          enabled: !queue.deleting,
                          child: const Row(
                            children: [
                              Icon(Icons.drive_file_move_outline),
                              SizedBox(width: 12),
                              Text('Экспорт в файлы'),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          enabled: !queue.deleting && !queue.inQueue(item),
                          child: const Row(
                            children: [
                              Icon(Icons.delete_outline),
                              SizedBox(width: 12),
                              Text('Удалить серию'),
                            ],
                          ),
                        ),
                      ],
                    ),
              onTap: selecting
                  ? () => toggle(item)
                  : () {
                      final sources = [
                        downloadedSource(
                          queue.forAnime(item['anime_id'] as int),
                        )!,
                      ];
                      final selection = downloadedSelection(
                        sources,
                        player: item['player'] as String,
                        dubber: item['dubber'] as String,
                        episode: item['episode'] as String,
                      );
                      openPlayer(
                        context,
                        queue.core,
                        item,
                        availableSources: sources,
                        selection: selection,
                      );
                    },
            ),
          if (!selecting && removable.length > 1)
            TextButton.icon(
              onPressed: queue.deleting
                  ? null
                  : () => _delete(context, queue, removable),
              icon: const Icon(Icons.delete_outline),
              label: Text('Удалить серии · ${fileSize(_sum(removable))}'),
            ),
        ],
      ),
    );
  }
}
