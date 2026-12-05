import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/anime_record.dart';
import '../../shared/widgets/anime_list.dart';
import '../../shared/widgets/paged_anime_list.dart';
import 'collections.dart';

class LibraryPage extends StatefulWidget {
  const LibraryPage(this.core, this.initial, {super.key});
  final CoreCall core;
  final String initial;
  @override
  State<LibraryPage> createState() => _LibraryState();
}

class _LibraryState extends State<LibraryPage> {
  late String group = groups.containsKey(widget.initial)
      ? widget.initial
      : 'history';
  @override
  Widget build(BuildContext context) => Column(
    children: [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            for (final entry in groups.entries)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: ChoiceChip(
                  label: Text(entry.value),
                  selected: group == entry.key,
                  onSelected: (_) => setState(() => group = entry.key),
                ),
              ),
          ],
        ),
      ),
      Expanded(
        child: ValueListenableBuilder(
          valueListenable: libraryRevision,
          builder: (_, revision, _) => AnimeList(
            key: ValueKey((group, revision)),
            loadPage: (offset, onCached) async => AnimePage.fromRows(
              rows(
                await loadCore(widget.core, 'collection', {
                  'collection': group,
                  'offset': offset,
                }, (data) => onCached(rows(data).map(card).toList())),
              ).map(card).toList(),
              offset,
            ),
          ),
        ),
      ),
    ],
  );
}
