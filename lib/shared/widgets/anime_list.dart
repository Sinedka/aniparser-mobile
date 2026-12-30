import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import 'anime_summary_card.dart';
import 'loading_skeleton.dart';
import 'paged_anime_list.dart';
import 'poster_card.dart';
import 'effects.dart';

class AnimeList extends StatelessWidget {
  const AnimeList({
    super.key,
    required this.loadPage,
    this.wrapItem,
    this.grid = false,
    this.emptyHint,
  });
  final bool grid;
  final String? emptyHint;
  final LoadAnimePage loadPage;
  final Widget Function(RecordData item, Widget card)? wrapItem;

  @override
  Widget build(BuildContext context) => PagedAnimeList(
    loadPage: loadPage,
    empty: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.video_library_outlined,
              size: 38,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text('Пока пусто', style: Theme.of(context).textTheme.titleMedium),
            if (emptyHint != null)
              Text(emptyHint!, textAlign: TextAlign.center),
          ],
        ),
      ),
    ),
    placeholder: grid ? const PosterSkeleton() : const RowSkeleton(),
    buildList: (count, builder) => Entrance(
      revision: grid,
      child: grid
          ? LayoutBuilder(
              builder: (context, constraints) {
                final cols = ((constraints.maxWidth - 20) / 152).floor().clamp(
                  2,
                  8,
                );
                final width =
                    (constraints.maxWidth - 32 - (cols - 1) * 12) / cols;
                return GridView.builder(
                  primary: false,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(
                    16,
                    4,
                    16,
                    4 + MediaQuery.paddingOf(context).bottom,
                  ),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    mainAxisExtent:
                        width * 1.4 +
                        12 +
                        MediaQuery.textScalerOf(context).scale(16) * 4.5,
                  ),
                  itemCount: count,
                  itemBuilder: builder,
                );
              },
            )
          : ListView.builder(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              primary: false,
              itemCount: count,
              itemBuilder: builder,
            ),
    ),
    buildItem: (item) {
      final card = grid
          ? PosterCard(item)
          : AnimeSummaryCard(
              item,
              onTap: () =>
                  Navigator.pushNamed(context, '/anime/${item['anime_id']}'),
            );
      return wrapItem?.call(item, card) ?? card;
    },
  );
}

class LayoutToggle extends StatelessWidget {
  const LayoutToggle(this.grid, this.onChanged, {super.key});
  final bool grid;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: grid ? 'Показать списком' : 'Показать сеткой',
    icon: Icon(grid ? Icons.view_list_outlined : Icons.grid_view_rounded),
    onPressed: () => onChanged(!grid),
  );
}
