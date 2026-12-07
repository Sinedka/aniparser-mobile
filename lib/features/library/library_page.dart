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

  Future<bool> removeFromCollection(String collection, int id) async {
    try {
      await widget.core('change', {
        'collection': collection,
        'id': id,
        'add': false,
      });
      libraryRevision.value++;
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось убрать аниме из списка\n$error')),
        );
      }
      return false;
    }
  }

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
          builder: (context, revision, _) {
            final collection = group;
            final colors = Theme.of(context).colorScheme;
            return AnimeList(
              key: ValueKey((collection, revision)),
              loadPage: (offset, onCached) async => AnimePage.fromRows(
                rows(
                  await loadCore(widget.core, 'collection', {
                    'collection': collection,
                    'offset': offset,
                  }, (data) => onCached(rows(data).map(card).toList())),
                ).map(card).toList(),
                offset,
              ),
              wrapItem: (item, child) {
                final id = item['anime_id'];
                if (id is! int || id <= 0) return child;
                return Dismissible(
                  key: ValueKey((collection, id)),
                  direction: DismissDirection.endToStart,
                  // A successful removal replaces the list via libraryRevision.
                  resizeDuration: null,
                  confirmDismiss: (_) => removeFromCollection(collection, id),
                  background: Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    alignment: AlignmentDirectional.centerEnd,
                    decoration: BoxDecoration(
                      color: colors.errorContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.delete_outline,
                      color: colors.onErrorContainer,
                    ),
                  ),
                  child: child,
                );
              },
            );
          },
        ),
      ),
    ],
  );
}
