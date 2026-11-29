import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/anime_record.dart';
import '../../shared/widgets/anime_list.dart';
import '../../shared/widgets/query_view.dart';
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
  int offset = 0;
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
                  onSelected: (_) => setState(() {
                    group = entry.key;
                    offset = 0;
                  }),
                ),
              ),
          ],
        ),
      ),
      Expanded(
        child: ValueListenableBuilder(
          valueListenable: libraryRevision,
          builder: (_, revision, _) => QueryView(
            key: ValueKey('$group-$offset-$revision'),
            () => widget.core('collection', {
              'collection': group,
              'offset': offset,
            }),
            (data) => Column(
              children: [
                Expanded(
                  child: AnimeList(
                    rows(data).map(card).toList(),
                    key: PageStorageKey('$group-$offset'),
                  ),
                ),
                if (offset > 0 || rows(data).length == 50)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      TextButton(
                        onPressed: offset > 0
                            ? () => setState(() => offset -= 50)
                            : null,
                        child: const Text('Назад'),
                      ),
                      TextButton(
                        onPressed: rows(data).length == 50
                            ? () => setState(() => offset += 50)
                            : null,
                        child: const Text('Далее'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}
