import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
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
  late Future<List<RecordData>>? anilibria = _loadAnilibria();
  bool openingPlayer = false;

  @override
  bool get wantKeepAlive => true;

  Future<List<RecordData>>? _loadAnilibria() => hasAnilibria(widget.anime)
      ? loadAnilibriaEpisodes(widget.core, widget.anime['anime_id'] as int)
      : null;

  @override
  void didUpdateWidget(EpisodeBrowser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (anilibriaAlias(oldWidget.anime) != anilibriaAlias(widget.anime)) {
      anilibria = _loadAnilibria();
    }
  }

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

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<List<RecordData>>(
      key: ValueKey(anilibriaAlias(widget.anime)),
      future: anilibria,
      builder: (context, snapshot) {
        final extra = snapshot.data ?? [];
        final sources = [
          ...widget.sources,
          if (extra.isNotEmpty) anilibriaSource(extra),
        ];
        final saved = widget.anime['save_data'] as RecordData?;
        final loading = snapshot.connectionState == ConnectionState.waiting;
        if (sources.isEmpty) {
          if (loading) return const Center(child: CircularProgressIndicator());
          if (!snapshot.hasError) {
            return const Center(child: Text('Нет доступных серий'));
          }
          return Center(child: _retry());
        }

        final source = playbackIndex(
          sources,
          'name',
          playerName ?? saved?['player'],
        );
        final name = sources[source]['name'] as String;
        final dubbers = rows(sources[source]['dubbers']);
        final savedDubber = name == saved?['player']
            ? (saved?['dubber'])
            : null;
        final dub = playbackIndex(dubbers, 'name', dubberName ?? savedDubber);
        final voice = dubbers[dub]['name'] as String;
        final episodes = rows(dubbers[dub]['episodes']);
        return ListView.builder(
          key: const PageStorageKey('episodes'),
          padding: const EdgeInsets.all(16),
          itemCount: episodes.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _dropdown('Плеер', sources, source, (index) {
                    setState(() {
                      playerName = sources[index]['name'] as String;
                      dubberName = null;
                    });
                  }),
                  if (loading) const LinearProgressIndicator(),
                  if (snapshot.hasError) _retry(),
                  const SizedBox(height: 12),
                  _dropdown('Озвучка', dubbers, dub, (index) {
                    setState(
                      () => dubberName = dubbers[index]['name'] as String,
                    );
                  }),
                  const SizedBox(height: 16),
                  Text('Серии', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                ],
              );
            }
            final episode = index - 1;
            final number = episodes[episode]['number'] as String;
            final savedEpisode =
                name == saved?['player'] &&
                voice == saved?['dubber'] &&
                number == saved?['episode'];
            return Card(
              color: Theme.of(context).cardColor,
              clipBehavior: Clip.antiAlias,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(number.isEmpty ? 'Смотреть' : 'Серия $number'),
                selected: savedEpisode,
                trailing: const Icon(Icons.play_arrow_rounded),
                onTap: () => _play(sources, (
                  source: source,
                  dub: dub,
                  episode: episode,
                )),
              ),
            );
          },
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

  Widget _retry() => TextButton(
    onPressed: () => setState(() => anilibria = _loadAnilibria()),
    child: const Text('Повторить загрузку AniLibria'),
  );
}
