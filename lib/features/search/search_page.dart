import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/widgets/anime_list.dart';
import '../../shared/widgets/paged_anime_list.dart';
import '../library/collections.dart';
import 'catalog_filter_sheet.dart';
import '../../shared/widgets/effects.dart';

class SearchPage extends StatefulWidget {
  const SearchPage(
    this.core, {
    super.key,
    this.initialFilters = const {},
    this.showCatalogFilters = true,
  });
  final CoreCall core;
  final RecordData initialFilters;
  final bool showCatalogFilters;
  @override
  State<SearchPage> createState() => _SearchState();
}

class _SearchState extends State<SearchPage> {
  final input = TextEditingController();
  bool grid = false;
  bool hasText = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  String query = '';
  late RecordData appliedFilters = widget.initialFilters;
  int searchRevision = 0;
  bool showLengthError = false;
  Map<String, String>? genreOptions;

  bool isTooShort(String text) => text.isNotEmpty && text.characters.length < 3;

  void updateValidation(String value) {
    final tooShort = isTooShort(value.trim());
    if (showLengthError != tooShort || hasText != value.isNotEmpty) {
      setState(() {
        showLengthError = tooShort;
        hasText = value.isNotEmpty;
      });
    }
  }

  void submit(String value) {
    final text = value.trim();
    if (isTooShort(text)) {
      updateValidation(value);
      return;
    }
    setState(() {
      showLengthError = false;
      hasText = value.isNotEmpty;
      query = text;
      searchRevision++;
    });
  }

  Future<Map<String, String>> loadGenreOptions() async {
    return genreOptions ??= {
      for (final genre in rows(await widget.core('genres', const {})))
        (genre['value'] as int).toString(): genre['title'] as String,
    };
  }

  Future<void> filters() async {
    FocusScope.of(context).unfocus();
    final selected = await showModalBottomSheet<RecordData>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: .38),
      elevation: 0,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (_) => FrostedPanel(
        radius: const BorderRadius.vertical(top: Radius.circular(26)),
        child: CatalogFilterSheet(appliedFilters, loadGenres: loadGenreOptions),
      ),
    );
    if (selected != null && mounted) {
      setState(() {
        if (!isTooShort(input.text.trim())) query = input.text.trim();
        appliedFilters = selected;
        searchRevision++;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final params = {'query': query, ...appliedFilters};
    final excludesCollections = params.containsKey('exclude_collections');
    Widget results(int? collectionRevision) => AnimeList(
      grid: grid,
      emptyHint: 'Попробуйте другое название или измените фильтры',
      key: ValueKey((searchRevision, collectionRevision)),
      loadPage: (offset, onCached) async {
        final data = await loadCore(
          widget.core,
          excludesCollections ? 'searchPage' : 'search',
          {...params, 'offset': offset},
          (cached) =>
              onCached(rows(excludesCollections ? cached['results'] : cached)),
        );
        return excludesCollections
            ? AnimePage(rows(data['results']), data['next_offset'] as int?)
            : AnimePage.fromRows(rows(data), offset);
      },
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: input,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    prefixIcon: IconButton(
                      tooltip: 'Найти',
                      icon: const Icon(Icons.search),
                      onPressed: () {
                        FocusScope.of(context).unfocus();
                        submit(input.text);
                      },
                    ),
                    hintText: 'Название',
                    errorText: showLengthError
                        ? 'Нужно минимум 3 символа'
                        : null,
                    errorMaxLines: 2,
                    suffixIcon: !hasText
                        ? null
                        : IconButton(
                            tooltip: 'Очистить поиск',
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              input.clear();
                              submit('');
                            },
                          ),
                  ),
                  onChanged: updateValidation,
                  onSubmitted: submit,
                ),
              ),
              if (widget.showCatalogFilters)
                IconButton(
                  tooltip: 'Фильтры',
                  onPressed: filters,
                  icon: Badge(
                    isLabelVisible: appliedFilters.isNotEmpty,
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    child: const Icon(Icons.tune),
                  ),
                ),
              LayoutToggle(grid, (value) => setState(() => grid = value)),
            ],
          ),
        ),
        if (widget.showCatalogFilters &&
            appliedFilters.isNotEmpty &&
            MediaQuery.viewInsetsOf(context).bottom == 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Фильтры: ${appliedFilters.keys.where((key) => key != 'sort_forward').length}',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('Сбросить фильтры'),
                  onPressed: () => setState(() {
                    appliedFilters = {};
                    searchRevision++;
                  }),
                ),
              ],
            ),
          ),
        Expanded(
          child: excludesCollections
              ? ValueListenableBuilder(
                  valueListenable: libraryRevision,
                  builder: (_, revision, _) => results(revision),
                )
              : results(null),
        ),
      ],
    );
  }
}
