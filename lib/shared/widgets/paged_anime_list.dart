import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';

// The native search and collection commands both return up to 50 records.
const _pageSize = 50;

class PagedAnimeList extends StatefulWidget {
  const PagedAnimeList({
    super.key,
    required this.loadPage,
    required this.buildItem,
    required this.buildList,
    required this.placeholder,
    required this.empty,
  });

  final Future<List<RecordData>> Function(int offset) loadPage;
  final Widget Function(RecordData item) buildItem;
  final Widget Function(int itemCount, IndexedWidgetBuilder builder) buildList;
  final Widget placeholder, empty;

  @override
  State<PagedAnimeList> createState() => _PagedAnimeListState();
}

class _PagedAnimeListState extends State<PagedAnimeList> {
  final items = <RecordData>[];
  final seenIds = <int>{};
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
    try {
      final page = await widget.loadPage(offset);
      if (!mounted) return;
      setState(() {
        for (final item in page) {
          final id = item['anime_id'];
          if (id is! int || seenIds.add(id)) items.add(item);
        }
        offset += page.length;
        hasMore = page.length == _pageSize;
      });
    } catch (failure) {
      if (mounted) setState(() => error = failure);
    } finally {
      loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty && !hasMore) return widget.empty;
    final tailCount = !hasMore ? 0 : (items.isEmpty && error == null ? 6 : 1);
    return widget.buildList(items.length + tailCount, (_, index) {
      if (index < items.length) return widget.buildItem(items[index]);
      if (error != null) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Ошибка загрузки\n$error',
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
      if (!loading && index == items.length) {
        final requestedOffset = offset;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && offset == requestedOffset && error == null) loadNext();
        });
      }
      return Semantics(
        label: index == items.length ? 'Загрузка' : null,
        excludeSemantics: true,
        child: widget.placeholder,
      );
    });
  }
}
