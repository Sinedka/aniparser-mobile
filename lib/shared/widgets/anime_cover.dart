import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../app/offline_mode.dart';
import '../../core/core_api.dart';
import '../../features/downloads/download_queue.dart';
import '../../features/library/collections.dart';
import '../../features/library/poster_statuses.dart';
import '../anime_record.dart';
import '../../diagnostics/journal.dart';

class AnimeCover extends StatefulWidget {
  const AnimeCover(
    this.item, {
    super.key,
    this.lookupDownloaded = false,
    this.showStatus = true,
  });

  final RecordData item;
  final bool lookupDownloaded;
  final bool showStatus;

  @override
  State<AnimeCover> createState() => _AnimeCoverState();
}

class _AnimeCoverState extends State<AnimeCover> {
  (DownloadQueue, int, Uri?)? _requested;

  @override
  Widget build(BuildContext context) {
    final queue = DownloadScope.of(context);
    final id = widget.item['anime_id'];
    final offline = OfflineScope.of(context)?.active == true;
    final url = offline ? null : posterUrls(widget.item).firstOrNull;
    String? local;
    if (queue != null && id is int) {
      unawaited(queue.ready);
      local = queue.posterPath(id);
      final request = (queue, id, url);
      if (!offline &&
          local == null &&
          (url != null || widget.lookupDownloaded) &&
          _requested != request &&
          queue.forAnime(id).isNotEmpty) {
        _requested = request;
        final item = widget.item;
        final lookup = widget.lookupDownloaded;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(queue.cachePoster(item, lookup: lookup));
        });
      }
    }
    final accent = Theme.of(context).colorScheme.primary;
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.alphaBlend(
              accent.withValues(alpha: .085),
              const Color(0xff1f1f1f),
            ),
            const Color(0xff1f1f1f),
            Theme.of(context).cardColor,
          ],
        ),
      ),
      child: const Center(
        child: Icon(Icons.movie_outlined, color: Colors.white54),
      ),
    );
    final instant = MediaQuery.disableAnimationsOf(context);
    Widget reveal(
      BuildContext context,
      Widget child,
      int? frame,
      bool synchronous,
    ) {
      if (synchronous || instant) return child;
      return AnimatedOpacity(
        opacity: frame == null ? 0 : 1,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        child: child,
      );
    }

    final remote = url == null
        ? fallback
        : _NetworkCover(
            key: ValueKey(url),
            url: url.toString(),
            fallback: fallback,
            reveal: reveal,
          );
    final cover = ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: AspectRatio(
        aspectRatio: 5 / 7,
        child: local == null
            ? remote
            : Image.file(
                File(local),
                frameBuilder: reveal,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => remote,
              ),
      ),
    );
    if (!widget.showStatus) return cover;
    final initial = WatchStatus.fromCode(widget.item['status']);
    final statuses = PosterStatuses.of(context);
    if (statuses == null || id is! int || id <= 0) {
      return _frame(initial, cover);
    }
    return ValueListenableBuilder(
      valueListenable: statuses.lookup(id),
      child: cover,
      builder: (_, status, child) => _frame(status ?? initial, child!),
    );
  }

  Widget _frame(WatchStatus status, Widget cover) => Semantics(
    label: status == WatchStatus.unwatched ? null : status.label,
    child: DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(13),
        border: status == WatchStatus.unwatched
            ? null
            : Border.all(color: status.color, width: 2.5),
      ),
      child: cover,
    ),
  );
}

class _NetworkCover extends StatefulWidget {
  const _NetworkCover({
    super.key,
    required this.url,
    required this.fallback,
    required this.reveal,
  });

  final String url;
  final Widget fallback;
  final ImageFrameBuilder reveal;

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
    frameBuilder: (context, child, frame, synchronous) {
      if (frame != null) _report(cached: synchronous);
      return widget.reveal(context, child, frame, synchronous);
    },
    errorBuilder: (_, error, _) {
      _report(error: error);
      return widget.fallback;
    },
  );
}
