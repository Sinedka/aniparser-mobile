import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../anime_record.dart';
import 'anime_cover.dart';
import 'loading_skeleton.dart';
import 'paged_anime_list.dart';

class AnimeList extends StatelessWidget {
  const AnimeList({super.key, required this.loadPage, this.buildItem});
  final LoadAnimePage loadPage;
  final Widget Function(RecordData item)? buildItem;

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
    buildItem: buildItem ?? (item) => _buildTile(context, item),
  );

  Widget _buildTile(BuildContext context, RecordData item) => ListTile(
    leading: AnimeCover(item),
    title: Text(titleOf(item)),
    subtitle: item['save_data'] == null
        ? null
        : Text(
            'Серия ${item['save_data']['episode']} · ${Duration(seconds: item['save_data']['time'] ?? 0).inMinutes} мин',
          ),
    onTap: () => Navigator.pushNamed(context, '/anime/${item['anime_id']}'),
  );
}
