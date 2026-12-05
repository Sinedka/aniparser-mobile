import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../diagnostics/journal.dart';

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
            : _NetworkCover(
                key: ValueKey(url),
                url: url.startsWith('//') ? 'https:$url' : url,
                fallback: fallback,
              ),
      ),
    );
  }
}

class _NetworkCover extends StatefulWidget {
  const _NetworkCover({super.key, required this.url, required this.fallback});

  final String url;
  final Widget fallback;

  @override
  State<_NetworkCover> createState() => _NetworkCoverState();
}

class _NetworkCoverState extends State<_NetworkCover> {
  final _loading = Stopwatch()..start();
  bool _logged = false;

  void _report({Object? error, bool cached = false}) {
    if (_logged) return;
    _logged = true;
    if (!cached) {
      final result = switch (error) {
        null => 'изображение готово',
        NetworkImageLoadException(:final statusCode) => 'HTTP $statusCode',
        _ => 'ошибка загрузки (${error.runtimeType})',
      };
      appJournal.add(
        'Постер · $result · ${_loading.elapsedMilliseconds} мс',
        level: error == null ? LogLevel.info : LogLevel.warning,
      );
    }
  }

  @override
  Widget build(BuildContext context) => Image.network(
    widget.url,
    fit: BoxFit.cover,
    frameBuilder: (_, child, frame, synchronous) {
      if (frame != null) _report(cached: synchronous);
      return child;
    },
    errorBuilder: (_, error, _) {
      _report(error: error);
      return widget.fallback;
    },
  );
}
