import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../core/failure_message.dart';

// The native search and collection commands both return up to 50 records.
const _pageSize = 50;

class AnimePage {
  const AnimePage(this.items, this.nextOffset);

  AnimePage.fromRows(List<RecordData> items, int offset)
    : this(items, items.length == _pageSize ? offset + items.length : null);

  final List<RecordData> items;
  final int? nextOffset;
}

typedef LoadAnimePage = Future<AnimePage> Function(
  int offset,
  void Function(List<RecordData>) onCached,
);

class PagedAnimeList extends StatefulWidget {
  const PagedAnimeList({
    super.key,
    required this.loadPage,
    required this.buildItem,
    required this.buildList,
    required this.placeholder,
    required this.empty,
  });

  final LoadAnimePage loadPage;
  final Widget Function(RecordData item) buildItem;
  final Widget Function(int itemCount, IndexedWidgetBuilder builder) buildList;
  final Widget placeholder, empty;

  @override
  State<PagedAnimeList> createState() => _PagedAnimeListState();
}

class _PagedAnimeListState extends State<PagedAnimeList> {
  final items = <RecordData>[];
  final seenIds = <int>{};
  List<RecordData> preview = [];
  int offset = 0;
  bool loading = false, hasMore = true;
  Object? error;

  @override
  void initState() {
    super.initState();
    loadNext();
  }

  Future<void> loadNext() async {
    if (loading || !hasMore) return;
    loading = true;
    List<RecordData> newItems(List<RecordData> page) {
      final ids = {...seenIds};
      return [
        for (final item in page)
          if (item['anime_id'] is! int || ids.add(item['anime_id'] as int))
            item,
      ];
    }

    try {
      final page = await widget.loadPage(offset, (cached) {
        if (mounted) setState(() => preview = newItems(cached));
      });
      if (!mounted) return;
      setState(() {
        preview = [];
        for (final item in newItems(page.items)) {
          final id = item['anime_id'];
          if (id is int) seenIds.add(id);
          items.add(item);
        }
        final next = page.nextOffset;
        hasMore = next != null && next > offset;
        offset = next ?? offset;
      });
    } catch (failure) {
      if (mounted) setState(() => error = failure);
    } finally {
      loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = items.length + preview.length;
    if (count == 0 && !hasMore) return widget.empty;
    final tailCount = !hasMore ? 0 : (count == 0 && error == null ? 6 : 1);
    return widget.buildList(count + tailCount, (_, index) {
      if (index < items.length) return widget.buildItem(items[index]);
      if (index < count) return widget.buildItem(preview[index - items.length]);
      if (error != null) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                failureMessage(
                  error,
                  'Не удалось загрузить данные. Попробуйте ещё раз.',
                ),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              TextButton(
                onPressed: () {
                  setState(() => error = null);
                  loadNext();
                },
                child: const Text('Повторить'),
              ),
            ],
          ),
        );
      }
      // A lazy list builds this trailing item only near its visible range.
      if (!loading && index == count) {
        final requestedOffset = offset;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && offset == requestedOffset && error == null) loadNext();
        });
      }
      return Semantics(
        label: index == count ? 'Загрузка' : null,
        excludeSemantics: true,
        child: widget.placeholder,
      );
    });
  }
}
