import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import 'anime_summary_card.dart';
import 'loading_skeleton.dart';
import 'paged_anime_list.dart';

class AnimeList extends StatelessWidget {
  const AnimeList({super.key, required this.loadPage, this.wrapItem});
  final LoadAnimePage loadPage;
  final Widget Function(RecordData item, Widget card)? wrapItem;

  @override
  Widget build(BuildContext context) => PagedAnimeList(
    loadPage: loadPage,
    empty: const Center(child: Text('Пока пусто')),
    placeholder: const RowSkeleton(),
    buildList: (count, builder) => ListView.builder(
      primary: false,
      itemCount: count,
      itemBuilder: builder,
    ),
    buildItem: (item) {
      final card = AnimeSummaryCard(
        item,
        onTap: () => Navigator.pushNamed(context, '/anime/${item['anime_id']}'),
      );
      return wrapItem?.call(item, card) ?? card;
    },
  );
}
