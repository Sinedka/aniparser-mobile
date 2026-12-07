import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/widgets/anime_list.dart';
import '../../shared/widgets/paged_anime_list.dart';
import '../library/collections.dart';
import 'catalog_filter_sheet.dart';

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
  String query = '';
  late RecordData appliedFilters = widget.initialFilters;
  int searchRevision = 0;
  bool showLengthError = false;
  Map<String, String>? genreOptions;

  bool isTooShort(String text) => text.isNotEmpty && text.characters.length < 3;

  void updateValidation(String value) {
    final tooShort = isTooShort(value.trim());
    if (showLengthError != tooShort) {
      setState(() => showLengthError = tooShort);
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
      builder: (_) =>
          CatalogFilterSheet(appliedFilters, loadGenres: loadGenreOptions),
    );
    if (selected != null && mounted) {
      setState(() {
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
          padding: const EdgeInsets.all(16),
          child: TextField(
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              labelText: 'Название аниме',
              errorText: showLengthError ? 'Нужно минимум 3 символа' : null,
              suffixIcon: widget.showCatalogFilters
                  ? IconButton(
                      tooltip: 'Фильтры',
                      onPressed: filters,
                      icon: const Icon(Icons.tune),
                    )
                  : null,
            ),
            onChanged: updateValidation,
            onSubmitted: submit,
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
