import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';

class AnimeCover extends StatelessWidget {
  const AnimeCover(this.item, {super.key});
  final RecordData item;
  @override
  Widget build(BuildContext context) {
    final image = item['poster'] as RecordData?;
    final url = ['huge', 'big', 'medium', 'small']
        .map((k) => image?[k])
        .whereType<String>()
        .where((s) => s.isNotEmpty)
        .firstOrNull;
    const fallback = ColoredBox(
      color: Color(0xff1f1f1f),
      child: Center(child: Icon(Icons.movie_outlined)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: AspectRatio(
        aspectRatio: 5 / 7,
        child: url == null
            ? fallback
            : Image.network(
                url.startsWith('//') ? 'https:$url' : url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}
