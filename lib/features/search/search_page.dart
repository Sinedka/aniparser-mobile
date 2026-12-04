import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/widgets/anime_list.dart';
import '../../shared/widgets/anime_summary_card.dart';

class SearchPage extends StatefulWidget {
  const SearchPage(this.core, {super.key});
  final CoreCall core;
  @override
  State<SearchPage> createState() => _SearchState();
}

class _SearchState extends State<SearchPage> {
  Timer? debounce;
  String query = '';
  String sort = '';
  int rating = 0;

  void submit(String value) {
    debounce?.cancel();
    final text = value.trim();
    if (query != text) setState(() => query = text);
  }

  Future<void> filters() async {
    var selectedSort = sort;
    var minimum = rating;
    final apply = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Сортировка',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final entry in const {
                      '': 'По умолчанию',
                      'rating': 'Рейтинг',
                      'year': 'Год',
                      'title': 'Название',
                    }.entries)
                      ChoiceChip(
                        label: Text(entry.value),
                        selected: selectedSort == entry.key,
                        onSelected: (_) =>
                            refresh(() => selectedSort = entry.key),
                      ),
                  ],
                ),
                Text('Минимальный рейтинг · $minimum'),
                Slider(
                  value: minimum.toDouble(),
                  min: 0,
                  max: 10,
                  divisions: 10,
                  onChanged: (v) => refresh(() => minimum = v.round()),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Применить'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (apply == true && mounted)
      setState(() {
        sort = selectedSort;
        rating = minimum;
      });
  }

  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(16),
        child: TextField(
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            labelText: 'Название аниме',
            suffixIcon: IconButton(
              tooltip: 'Фильтры',
              onPressed: filters,
              icon: const Icon(Icons.tune),
            ),
          ),
          onChanged: (value) {
            debounce?.cancel();
            debounce = Timer(
              const Duration(milliseconds: 350),
              () => submit(value),
            );
          },
          onSubmitted: submit,
        ),
      ),
      if (query.isNotEmpty)
        Expanded(
          child: AnimeList(
            key: ValueKey((query, sort, rating)),
            buildItem: (item) => AnimeSummaryCard(
              item,
              onTap: () =>
                  Navigator.pushNamed(context, '/anime/${item['anime_id']}'),
            ),
            loadPage: (offset, onCached) async => rows(
              await loadCore(widget.core, 'search', {
                'query': query,
                'offset': offset,
                if (sort.isNotEmpty) 'sort': sort,
                if (rating > 0) 'min_rating': rating,
              }, (data) => onCached(rows(data))),
            ),
          ),
        ),
    ],
  );
}
