import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../downloads/download_queue.dart';
import '../downloads/downloads_page.dart';
import '../player/playback_sources.dart';
import '../player/player_route.dart';

class EpisodeBrowser extends StatefulWidget {
  const EpisodeBrowser({
    super.key,
    required this.core,
    required this.anime,
    required this.sources,
    required this.onPlaybackClosed,
  });

  final CoreCall core;
  final RecordData anime;
  final List<RecordData> sources;
  final VoidCallback onPlaybackClosed;

  @override
  State<EpisodeBrowser> createState() => _EpisodeBrowserState();
}

class _EpisodeBrowserState extends State<EpisodeBrowser>
    with AutomaticKeepAliveClientMixin {
  String? playerName, dubberName;
  final filter = TextEditingController();
  @override
  void dispose() {
    filter.dispose();
    super.dispose();
  }

  bool openingPlayer = false;
  bool startingDownload = false;

  @override
  bool get wantKeepAlive => true;

  Future<void> _play(
    List<RecordData> sources,
    PlaybackSelection selection,
  ) async {
    if (openingPlayer) return;
    openingPlayer = true;
    try {
      await openPlayer(
        context,
        widget.core,
        widget.anime,
        availableSources: sources,
        selection: selection,
      );
      if (mounted) widget.onPlaybackClosed();
    } finally {
      openingPlayer = false;
    }
  }

  Future<void> _openDownloads(
    String player,
    String dubber,
    List<String> numbers,
  ) async {
    if (startingDownload) return;
    startingDownload = true;
    try {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          settings: const RouteSettings(name: '/downloads'),
          builder: (_) => OfflineGate(
            child: DownloadsPage(
              selection: (
                anime: widget.anime,
                player: player,
                dubber: dubber,
                episodes: numbers,
              ),
            ),
          ),
        ),
      );
    } finally {
      startingDownload = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final downloads = DownloadScope.of(context);
    final local = downloads == null
        ? null
        : downloadedSource(downloads.forAnime(widget.anime['anime_id'] as int));
    final sources = [...widget.sources, if (local != null) local];
    final saved = widget.anime['save_data'] as RecordData?;
    if (sources.isEmpty)
      return const Center(child: Text('Нет доступных серий'));
    final source = defaultPlaybackSource(
      sources,
      playerName ?? saved?['player'],
    );
    final name = sources[source]['name'] as String;
    final dubbers = rows(sources[source]['dubbers']);
    final savedDubber = name == saved?['player'] ? (saved?['dubber']) : null;
    final dub = playbackIndex(dubbers, 'name', dubberName ?? savedDubber);
    final voice = dubbers[dub]['name'] as String;
    final episodes = rows(dubbers[dub]['episodes']);
    final numbers = episodes
        .map((episode) => episode['number'] as String)
        .where((number) => number.isNotEmpty)
        .toSet()
        .toList();
    final query = episodes.length > 12 ? filter.text.trim().toLowerCase() : '';
    final visible = [
      for (var i = 0; i < episodes.length; i++)
        if ((episodes[i]['number'] as String).toLowerCase().contains(query)) i,
    ];
    final (originalPlayer, originalDubber) = playbackOrigin(
      sources[source],
      dubbers[dub],
    );
    final offline =
        downloads
            ?.forAnime(widget.anime['anime_id'] as int)
            .where(
              (e) =>
                  e['player'] == originalPlayer &&
                  e['dubber'] == originalDubber,
            )
            .map((e) => e['episode'])
            .toSet() ??
        {};
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      key: const PageStorageKey('episodes'),
      padding: const EdgeInsets.all(16),
      itemCount: visible.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _dropdown('Плеер', sources, source, (index) {
                setState(() {
                  filter.clear();
                  playerName = sources[index]['name'] as String;
                  dubberName = null;
                });
              }),
              const SizedBox(height: 12),
              _dropdown('Озвучка', dubbers, dub, (index) {
                setState(() {
                  filter.clear();
                  dubberName = dubbers[index]['name'] as String;
                });
              }),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Серии · ${episodes.length}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (downloads != null &&
                      name != downloadPlayer &&
                      numbers.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _openDownloads(name, voice, numbers),
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Скачать'),
                    ),
                ],
              ),
              if (episodes.length > 12)
                TextField(
                  controller: filter,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Номер серии',
                    suffixIcon: filter.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Очистить номер',
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(filter.clear),
                          ),
                  ),
                ),
              const SizedBox(height: 8),
              if (visible.isEmpty)
                const Text('Серия с таким номером не найдена'),
            ],
          );
        }
        final episode = visible[index - 1];
        final number = episodes[episode]['number'] as String;
        final savedEpisode =
            originalPlayer == saved?['player'] &&
            originalDubber == saved?['dubber'] &&
            number == saved?['episode'];
        return Card(
          color: Theme.of(context).cardColor,
          clipBehavior: Clip.antiAlias,
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            title: Text(number.isEmpty ? 'Смотреть' : 'Серия $number'),
            subtitle: savedEpisode ? const Text('Продолжить просмотр') : null,
            leading: offline.contains(number)
                ? const Tooltip(
                    message: 'Скачана',
                    child: Icon(Icons.offline_pin_outlined),
                  )
                : null,
            selectedTileColor: Theme.of(context).colorScheme.primary
                .withValues(alpha: .10),
            selected: savedEpisode,
            trailing: const Icon(Icons.play_arrow_rounded),
            onTap: () =>
                _play(sources, (source: source, dub: dub, episode: episode)),
          ),
        );
      },
    );
  }

  Widget _dropdown(
    String title,
    List<RecordData> options,
    int selected,
    ValueChanged<int> select,
  ) => InputDecorator(
    decoration: InputDecoration(
      labelText: title,
      border: const OutlineInputBorder(),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<int>(
        value: selected,
        isExpanded: true,
        menuMaxHeight: 360,
        borderRadius: BorderRadius.circular(12),
        items: [
          for (var index = 0; index < options.length; index++)
            DropdownMenuItem(
              value: index,
              child: Text(
                options[index]['name'] as String,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
        onChanged: (index) {
          if (index != null && index != selected) select(index);
        },
      ),
    ),
  );
}
