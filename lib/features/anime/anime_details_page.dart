import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/anime_record.dart';
import '../../shared/widgets/anime_cover.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/loading_skeleton.dart';
import '../../shared/widgets/query_view.dart';
import '../library/collections.dart';
import '../player/player_route.dart';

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
        const statuses = {
          1: 'planned',
          2: 'watching',
          3: 'completed',
          5: 'dropped',
        };
        final active = statuses[anime['status']];
        final alias = anime['remote_ids']?['anilibria_alias'];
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
          padding: const EdgeInsets.all(16),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(width: 140, child: AnimeCover(anime)),
            ),
            const SizedBox(height: 12),
            Text(
              titleOf(anime),
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            if (metadata.isNotEmpty) Text(metadata),
            if (genres.isNotEmpty) Text(genres),
            FilledButton.icon(
              icon: const Icon(Icons.play_arrow),
              label: Text(
                anime['save_data'] == null ? 'Смотреть' : 'Продолжить просмотр',
              ),
              onPressed:
                  rows(anime['players']).isEmpty &&
                      (alias == null || alias == '')
                  ? null
                  : () async {
                      await openPlayer(context, widget.core, anime);
                      if (mounted) setState(() => revision++);
                    },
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
            if (rows(anime['viewing_order'] ?? []).isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Порядок просмотра',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final related in rows(anime['viewing_order']))
                ListTile(
                  title: Text(titleOf(related)),
                  onTap:
                      related['anime_id'] == widget.id ||
                          (related['anime_id'] ?? 0) <= 0
                      ? null
                      : () => Navigator.pushNamed(
                          context,
                          '/anime/${related['anime_id']}',
                        ),
                ),
            ],
          ],
        );
      },
    ),
  );
}
