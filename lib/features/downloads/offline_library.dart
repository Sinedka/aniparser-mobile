part of 'downloads_page.dart';

/// Replace catalog routes without disturbing a player or an export in progress.
class OfflineGate extends StatelessWidget {
  const OfflineGate({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final mode = OfflineScope.of(context);
    if (mode == null) return child;
    if (!mode.ready)
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    return mode.active ? const OfflineLibrary() : child;
  }
}

class OfflineLibrary extends StatefulWidget {
  const OfflineLibrary({super.key});
  @override
  State<OfflineLibrary> createState() => _OfflineLibraryState();
}

class _OfflineLibraryState extends State<OfflineLibrary> {
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mode = OfflineScope.of(context)!;
    final queue = DownloadScope.of(context)!;
    final accent = Theme.of(context).colorScheme.primary;
    final query = search.text.trim().toLowerCase();
    final groups = <int, List<RecordData>>{};
    final files = queue.playable
        .where((item) => item['size'] != 0)
        .toList()
        .reversed;
    for (final item in files) {
      if (!titleOf(item).toLowerCase().contains(query)) continue;
      groups.putIfAbsent(item['anime_id'] as int, () => []).add(item);
    }
    final titles = groups.values.toList();
    return Scaffold(
      appBar: AppBar(
        titleSpacing: Navigator.of(context).canPop() ? 0 : 16,
        title: const Text(
          'AniParser',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          PopupMenuButton<bool>(
            tooltip: 'Офлайн-режим',
            onSelected: (manual) async {
              await mode.setManual(manual);
              if (!manual && !mode.online) {
                await mode.refresh();
                if (context.mounted && !mode.online)
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Нет интернета. Каталог откроется, когда связь восстановится.',
                      ),
                    ),
                  );
              }
            },
            itemBuilder: (_) => [
              CheckedPopupMenuItem(
                value: false,
                checked: !mode.manual,
                child: const Text('Автоматически'),
              ),
              CheckedPopupMenuItem(
                value: true,
                checked: mode.manual,
                child: const Text('Всегда офлайн'),
              ),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: accent.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_off_rounded, size: 17, color: accent),
                  const SizedBox(width: 6),
                  Text(
                    'Офлайн',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                  Icon(Icons.expand_more_rounded, color: accent, size: 16),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: 'Настройки',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.pushNamed(context, '/settings'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<void>(
          future: queue.ready,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done)
              return const Center(child: CircularProgressIndicator());
            return ListView.builder(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              itemCount: 1 + titles.length,
              itemBuilder: (context, index) {
                if (index > 0) {
                  final group = titles[index - 1];
                  return _SavedTitle(
                    queue,
                    group,
                    key: ValueKey(group.first['anime_id']),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'На устройстве',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    if (files.isNotEmpty) ...[
                      Text(
                        '${_series(files.length)} · ${fileSize(_sum(files))}',
                        style: const TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: search,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search_rounded),
                          hintText: 'Поиск по скачанному',
                          suffixIcon: search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Очистить поиск',
                                  icon: const Icon(Icons.close),
                                  onPressed: () => setState(search.clear),
                                ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (queue.storageError case final error?) Text(error),
                    if (titles.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 42),
                        child: Column(
                          children: [
                            Icon(
                              files.isEmpty
                                  ? Icons.download_for_offline_outlined
                                  : Icons.search_off_rounded,
                              size: 48,
                              color: accent,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              files.isEmpty
                                  ? 'Скачанных серий пока нет'
                                  : 'Ничего не найдено',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            if (files.isEmpty) ...[
                              const SizedBox(height: 8),
                              const Text(
                                'Скачайте серии в карточке аниме, когда будете онлайн.',
                                textAlign: TextAlign.center,
                              ),
                              if (mode.online)
                                TextButton(
                                  onPressed: () => mode.setManual(false),
                                  child: const Text('Открыть каталог'),
                                ),
                            ],
                          ],
                        ),
                      ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}
