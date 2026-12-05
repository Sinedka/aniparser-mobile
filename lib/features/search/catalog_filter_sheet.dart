import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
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
  'genres': (
    'Жанры',
    {
      'ekshen': 'Экшен',
      'priklyucheniya': 'Приключения',
      'komediya': 'Комедия',
      'drama': 'Драма',
      'romantika': 'Романтика',
      'fantastika': 'Фантастика',
      'fentezi': 'Фэнтези',
      'detektiv': 'Детектив',
      'triller': 'Триллер',
      'ugasy': 'Ужасы',
      'povsednevnost': 'Повседневность',
      'isekai': 'Исекай',
      'sport': 'Спорт',
    },
  ),
};

class CatalogFilterSheet extends StatefulWidget {
  const CatalogFilterSheet(this.initial, {super.key});

  final RecordData initial;

  @override
  State<CatalogFilterSheet> createState() => _CatalogFilterSheetState();
}

class _CatalogFilterSheetState extends State<CatalogFilterSheet> {
  late final draft = {...widget.initial};
  late final year = TextEditingController(
    text: widget.initial['to_year']?.toString(),
  );
  bool invalidYear = false;

  @override
  void dispose() {
    year.dispose();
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
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: .88,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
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
                    TextButton(onPressed: reset, child: const Text('Сбросить')),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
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
                    TextField(
                      controller: year,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Год выхода до (включительно)',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) {
                        if (invalidYear) setState(() => invalidYear = false);
                      },
                    ),
                  ],
                ),
              ),
              if (invalidYear)
                Text(
                  'Введите год четырьмя цифрами',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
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
