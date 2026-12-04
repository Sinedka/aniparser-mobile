import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/anime_record.dart';
import '../../shared/widgets/anime_cover.dart';
import '../../shared/widgets/anime_summary_card.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/loading_skeleton.dart';
import '../../shared/widgets/query_view.dart';
import '../library/collections.dart';
import '../player/playback_sources.dart';
import '../player/player_route.dart';
import 'episode_browser.dart';

class AnimeDetailsPage extends StatefulWidget {
  const AnimeDetailsPage(this.core, this.id, {super.key});
  final CoreCall core;
  final int id;
  @override
  State<AnimeDetailsPage> createState() => _DetailsState();
}

class _DetailsState extends State<AnimeDetailsPage> {
  int revision = 0;
  bool busy = false;
  Future<void> change(String group, bool add) async {
    setState(() => busy = true);
    try {
      await widget.core('change', {
        'collection': group,
        'add': add,
        'id': widget.id,
      });
      libraryRevision.value++;
      if (mounted) setState(() => revision++);
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const PageHeader('Об аниме'),
    body: QueryView(
      key: ValueKey(widget.id),
      revision: revision,
      loading: const DetailsSkeleton(),
      (onCached) =>
          loadCore(widget.core, 'details', {'id': widget.id}, onCached),
      (data) {
        final anime = data as RecordData;
        final sources = playbackSources(anime);
        final order = rows(anime['viewing_order'] ?? []);
        return DefaultTabController(
          length: 3,
          initialIndex: 1,
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                const TabBar(
                  tabs: [
                    Tab(text: 'Порядок'),
                    Tab(text: 'Описание'),
                    Tab(text: 'Серии'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      viewingOrder(order),
                      overview(
                        anime,
                        canPlay: sources.isNotEmpty || hasAnilibria(anime),
                      ),
                      EpisodeBrowser(
                        core: widget.core,
                        anime: anime,
                        sources: sources,
                        onPlaybackClosed: () => setState(() => revision++),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget viewingOrder(List<RecordData> order) {
    if (order.isEmpty) {
      return const Center(child: Text('Порядок просмотра пока недоступен'));
    }
    return ListView.builder(
      key: const PageStorageKey('viewing-order'),
      padding: const EdgeInsets.symmetric(vertical: 12),
      itemCount: order.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              'Порядок просмотра',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          );
        }
        final related = order[index - 1];
        final id = related['anime_id'];
        return AnimeSummaryCard(
          related,
          onTap: id is int && id > 0 && id != widget.id
              ? () => Navigator.pushNamed(context, '/anime/$id')
              : null,
        );
      },
    );
  }

  Widget overview(RecordData anime, {required bool canPlay}) {
    const statuses = {
      1: 'planned',
      2: 'watching',
      3: 'completed',
      5: 'dropped',
    };
    final active = statuses[anime['status']];
    final metadata = [
      anime['type']?['name'],
      if ((anime['year'] ?? 0) > 0) anime['year'],
      anime['anime_status']?['title'],
      if ((anime['rating']?['average'] ?? 0) > 0)
        '★ ${(anime['rating']['average'] as num).toStringAsFixed(1)}',
    ].where((v) => v != null && v != '').join(' · ');
    final genres = rows(anime['genres'] ?? [])
        .map((g) => g['title'])
        .whereType<String>()
        .join(', ');
    return ListView(
      key: const PageStorageKey('anime-overview'),
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(width: 140, child: AnimeCover(anime)),
        ),
        const SizedBox(height: 12),
        Text(titleOf(anime), style: Theme.of(context).textTheme.headlineSmall),
        if (metadata.isNotEmpty) Text(metadata),
        if (genres.isNotEmpty) Text(genres),
        FilledButton.icon(
          icon: const Icon(Icons.play_arrow),
          label: Text(
            anime['save_data'] == null ? 'Смотреть' : 'Продолжить просмотр',
          ),
          onPressed: canPlay
              ? () async {
                  await openPlayer(context, widget.core, anime);
                  if (mounted) setState(() => revision++);
                }
              : null,
        ),
        FilterChip(
          label: const Text('Избранное'),
          selected: anime['favorite'] == true,
          onSelected: busy ? null : (v) => change('favorites', v),
        ),
        Wrap(
          spacing: 6,
          children: [
            for (final group in statuses.values)
              ChoiceChip(
                label: Text(groups[group]!),
                selected: active == group,
                onSelected: busy ? null : (v) => change(group, v),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(anime['description'] ?? ''),
      ],
    );
  }
}
