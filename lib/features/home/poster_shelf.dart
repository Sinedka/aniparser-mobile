import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/anime_record.dart';
import '../../shared/widgets/anime_cover.dart';
import '../../shared/widgets/paged_anime_list.dart';
import '../../shared/widgets/loading_skeleton.dart';
import '../library/collections.dart';

class PosterShelf extends StatelessWidget {
  const PosterShelf(
    this.title,
    this.route,
    this.core, {
    super.key,
    this.history = false,
  });
  final String title, route;
  final CoreCall core;
  final bool history;
  @override
  Widget build(BuildContext context) {
    Widget section(Widget content) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
            TextButton(
              onPressed: () => Navigator.pushNamed(context, route),
              child: const Text('Все'),
            ),
          ],
        ),
        content,
      ],
    );
    Widget items(int revision) => PagedAnimeList(
      key: ValueKey(revision),
      loadPage: (offset, onCached) async => AnimePage.fromRows(
        rows(
          await loadCore(core, history ? 'collection' : 'search', {
            'offset': offset,
            if (history) 'collection': 'history',
            if (!history) ...{'status': 'ongoing', 'sort': 'views'},
          }, (data) => onCached(rows(data))),
        ),
        offset,
      ),
      buildItem: (item) => _PosterCard(card(item)),
      placeholder: const PosterSkeleton(),
      empty: history
          ? const SizedBox.shrink()
          : section(const Text('Нет онгоингов')),
      buildList: (count, builder) => section(
        SizedBox(
          height: 170 + MediaQuery.textScalerOf(context).scale(16) * 4.5,
          child: ListView.separated(
            key: PageStorageKey(title),
            scrollDirection: Axis.horizontal,
            itemCount: count,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) =>
                SizedBox(width: 110, child: builder(context, index)),
          ),
        ),
      ),
    );
    return history
        ? ValueListenableBuilder(
            valueListenable: libraryRevision,
            builder: (_, v, _) => items(v),
          )
        : items(0);
  }
}

class _PosterCard extends StatelessWidget {
  const _PosterCard(this.item);
  final RecordData item;
  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => Navigator.pushNamed(context, '/anime/${item['anime_id']}'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimeCover(item),
        const SizedBox(height: 4),
        Text(titleOf(item), maxLines: 2, overflow: TextOverflow.ellipsis),
        if (item['save_data']?['episode'] != null)
          Text('Серия ${item['save_data']['episode']}', maxLines: 1)
        else if (item['anime_status']?['title'] != null)
          Text(
            item['anime_status']['title'],
            maxLines: 1,
            style: Theme.of(context).textTheme.labelMedium,
          ),
      ],
    ),
  );
}
