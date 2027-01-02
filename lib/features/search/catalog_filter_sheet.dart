import 'package:material_ui/material_ui.dart';

import '../../shared/widgets/adaptive_form_dialog.dart';

import '../../core/core_api.dart';
import '../../core/failure_message.dart';
import '../library/collections.dart';

const _sortOptions = {
  '': 'По умолчанию',
  'views': 'Просмотры',
  'rating': 'Рейтинг',
  'year': 'Год',
  'title': 'Название',
};

const _catalogOptions = {
  'types': (
    'Формат',
    {
      'tv': 'Сериал',
      'movie': 'Полнометражное',
      'shorttv': 'Короткий сериал',
      'shortfilm': 'Короткометражное',
      'ova': 'OVA',
      'ona': 'ONA',
      'special': 'Спешл',
    },
  ),
  'status': (
    'Статус выхода',
    {'ongoing': 'Онгоинг', 'released': 'Вышел', 'announcement': 'Анонс'},
  ),
  'season': (
    'Сезон выхода',
    {'winter': 'Зима', 'spring': 'Весна', 'summer': 'Лето', 'autumn': 'Осень'},
  ),
};

class CatalogFilterSheet extends StatefulWidget {
  const CatalogFilterSheet(this.initial, {required this.loadGenres, super.key});

  final RecordData initial;
  final Future<Map<String, String>> Function() loadGenres;

  @override
  State<CatalogFilterSheet> createState() => _CatalogFilterSheetState();
}

class _CatalogFilterSheetState extends State<CatalogFilterSheet> {
  late final draft = {...widget.initial};
  late final year = TextEditingController(
    text: widget.initial['to_year']?.toString(),
  );
  Future<Map<String, String>>? genres;
  final genreSearch = TextEditingController();
  bool invalidYear = false;

  @override
  void dispose() {
    year.dispose();
    genreSearch.dispose();
    super.dispose();
  }

  void apply() {
    final text = year.text.trim();
    final yearLimit = int.tryParse(text);
    if (text.isNotEmpty &&
        (yearLimit == null || yearLimit < 1000 || yearLimit > 9999)) {
      setState(() => invalidYear = true);
      return;
    }
    draft.remove('to_year');
    Navigator.pop(context, {
      ...draft,
      if (yearLimit != null) 'to_year': yearLimit,
    });
  }

  void reset() {
    year.clear();
    genreSearch.clear();
    setState(() {
      invalidYear = false;
      draft.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final sort = draft['sort'] as String? ?? '';
    final ascending = draft['sort_forward'] as bool? ?? sort == 'title';
    final minRating = draft['min_rating'] as int? ?? 0;
    final maxRating = draft['max_rating'] as int? ?? 10;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final compact = MediaQuery.sizeOf(context).height - keyboard < 260;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: FractionallySizedBox(
        heightFactor: compact ? 1 : .88,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              if (!compact)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Фильтры каталога',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      TextButton(
                        onPressed: reset,
                        child: const Text('Сбросить'),
                      ),
                    ],
                  ),
                ),
              Expanded(
                key: const ValueKey('catalog-filter-list'),
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: _heading('Жанры'),
                      initiallyExpanded: widget.initial.containsKey('genres'),
                      children: [Builder(builder: (_) => _genreFilter())],
                    ),
                    const SizedBox(height: 16),
                    _heading('Сортировка'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final option in _sortOptions.entries)
                          ChoiceChip(
                            label: Text(option.value),
                            selected: sort == option.key,
                            onSelected: (selected) {
                              if (!selected) return;
                              setState(() {
                                draft.remove('sort_forward');
                                if (option.key.isEmpty) {
                                  draft.remove('sort');
                                } else {
                                  draft['sort'] = option.key;
                                }
                              });
                            },
                          ),
                      ],
                    ),
                    if (sort.isNotEmpty)
                      SwitchListTile(
                        title: const Text('По возрастанию'),
                        contentPadding: EdgeInsets.zero,
                        value: ascending,
                        onChanged: (value) =>
                            setState(() => draft['sort_forward'] = value),
                      ),
                    for (final entry in _catalogOptions.entries) ...[
                      const SizedBox(height: 16),
                      _heading(entry.value.$1),
                      _filterOptions(entry.key, entry.value.$2),
                    ],
                    const SizedBox(height: 16),
                    _heading('Скрыть из моих списков'),
                    _filterOptions('exclude_collections', {
                      for (final name in [
                        'watching',
                        'completed',
                        'planned',
                        'dropped',
                        'favorites',
                        'history',
                      ])
                        name: groups[name]!,
                    }),
                    const SizedBox(height: 16),
                    _heading('Рейтинг · $minRating–$maxRating'),
                    RangeSlider(
                      values: RangeValues(
                        minRating.toDouble(),
                        maxRating.toDouble(),
                      ),
                      min: 0,
                      max: 10,
                      divisions: 10,
                      labels: RangeLabels('$minRating', '$maxRating'),
                      onChanged: (range) => setState(() {
                        draft.remove('min_rating');
                        draft.remove('max_rating');
                        if (range.start > 0)
                          draft['min_rating'] = range.start.round();
                        if (range.end < 10)
                          draft['max_rating'] = range.end.round();
                      }),
                    ),
                    LabeledFormField(
                      label: 'Год выхода до (включительно)',
                      child: TextField(
                        key: const ValueKey('catalog-year-limit'),
                        controller: year,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) {
                          if (invalidYear) setState(() => invalidYear = false);
                        },
                      ),
                    ),
                  ],
                ),
              ),
              if (invalidYear && !compact)
                Text(
                  'Введите год четырьмя цифрами',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (compact && keyboard > 0)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => FocusScope.of(context).unfocus(),
                    icon: const Icon(Icons.keyboard_hide_outlined),
                    label: const Text('Скрыть клавиатуру'),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: apply,
                      child: const Text('Применить'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _heading(String label) =>
      Text(label, style: Theme.of(context).textTheme.titleMedium);

  Widget _genreFilter() => FutureBuilder(
    future: genres ??= widget.loadGenres(),
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator(semanticsLabel: 'Загрузка жанров');
      }
      if (snapshot.hasError) {
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Не удалось загрузить жанры'),
          subtitle: Text(failureMessage(snapshot.error, 'Попробуйте ещё раз.')),
          trailing: TextButton(
            onPressed: () => setState(() => genres = null),
            child: const Text('Повторить'),
          ),
        );
      }
      final options = snapshot.requireData;
      if (options.isEmpty) return const Text('Нет жанров');
      final query = genreSearch.text.trim().toLowerCase();
      final matches = {
        for (final option in options.entries)
          if (option.value.toLowerCase().contains(query))
            option.key: option.value,
      };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: genreSearch,
            decoration: const InputDecoration(labelText: 'Найти жанр'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          if (matches.isEmpty)
            const Text('Жанры не найдены')
          else
            _filterOptions('genres', matches),
        ],
      );
    },
  );

  Widget _filterOptions(String key, Map<String, String> options) {
    final selected = draft[key] as List<String>? ?? const [];
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (final option in options.entries)
          FilterChip(
            label: Text(option.value),
            selected: selected.contains(option.key),
            onSelected: (enabled) => setState(() {
              final values = <String>[
                for (final value
                    in draft[key] as List<String>? ?? const <String>[])
                  if (value != option.key) value,
                if (enabled) option.key,
              ];
              if (values.isEmpty) {
                draft.remove(key);
              } else {
                draft[key] = values;
              }
            }),
          ),
      ],
    );
  }
}
