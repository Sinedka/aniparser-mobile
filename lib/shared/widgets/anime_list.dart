import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../anime_record.dart';
import 'anime_cover.dart';

class AnimeList extends StatelessWidget {
  const AnimeList(this.items, {super.key});
  final List<RecordData> items;
  @override
  Widget build(BuildContext context) => items.isEmpty
      ? const Center(child: Text('Пока пусто'))
      : ListView.builder(
          itemCount: items.length,
          itemBuilder: (_, i) => ListTile(
            leading: AnimeCover(items[i]),
            title: Text(titleOf(items[i])),
            subtitle: items[i]['save_data'] == null
                ? null
                : Text(
                    'Серия ${items[i]['save_data']['episode']} · ${Duration(seconds: items[i]['save_data']['time'] ?? 0).inMinutes} мин',
                  ),
            onTap: () =>
                Navigator.pushNamed(context, '/anime/${items[i]['anime_id']}'),
          ),
        );
}
