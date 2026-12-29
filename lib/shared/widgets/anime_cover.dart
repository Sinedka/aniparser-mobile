import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../app/offline_mode.dart';
import '../../core/core_api.dart';
import '../../features/downloads/download_queue.dart';
import '../anime_record.dart';

class AnimeCover extends StatefulWidget {
  const AnimeCover(this.item, {super.key, this.lookupDownloaded = false});

  final RecordData item;
  final bool lookupDownloaded;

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
        : Image.network(
            url.toString(),
            frameBuilder: reveal,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => fallback,
          );
    return ClipRRect(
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
  }
}
