import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/anime_record.dart';
import '../../shared/widgets/anime_cover.dart';
import '../../shared/widgets/query_view.dart';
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
    Widget items(int revision) => QueryView(
      key: ValueKey(revision),
      () => history
          ? core('collection', {'collection': 'history'})
          : core('search', {'status': 'ongoing', 'sort': 'views'}),
      (data) {
        final list = rows(data);
        if (history && list.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pushNamed(context, route),
                  child: const Text('Все'),
                ),
              ],
            ),
            if (list.isEmpty)
              const Text('Нет онгоингов')
            else
              SizedBox(
                height: 170 + MediaQuery.textScalerOf(context).scale(16) * 4.5,
                child: ListView.separated(
                  key: PageStorageKey(title),
                  scrollDirection: Axis.horizontal,
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (_, i) =>
                      SizedBox(width: 110, child: _PosterCard(card(list[i]))),
                ),
              ),
          ],
        );
      },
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
