import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../anime_record.dart';
import 'anime_cover.dart';

class PosterCard extends StatefulWidget {
  const PosterCard(this.item, {super.key});
  final RecordData item;

  @override
  State<PosterCard> createState() => _PosterCardState();
}

class _PosterCardState extends State<PosterCard> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final theme = Theme.of(context);
    final episode = item['save_data']?['episode'];
    final time = item['save_data']?['time'];
    final rating = item['rating']?['average'];
    final status = item['anime_status']?['title'];
    final year = item['year'];
    final caption = episode != null
        ? 'Серия $episode'
        : [
            if (year is int && year > 0) '$year',
            if (status is String && status.isNotEmpty) status,
          ].join(' · ');
    final instant = MediaQuery.disableAnimationsOf(context);
    return AnimatedScale(
      scale: pressed && !instant ? .965 : 1,
      duration: Duration(
        milliseconds: instant
            ? 0
            : pressed
            ? 90
            : 190,
      ),
      curve: Curves.easeOutCubic,
      child: InkWell(
        onHighlightChanged: (value) {
          if (mounted && !instant) setState(() => pressed = value);
        },
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.pushNamed(context, '/anime/${item['anime_id']}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                AnimeCover(item),
                Positioned.fill(
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .09),
                        ),
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0x70000000)],
                          stops: [.60, 1],
                        ),
                      ),
                    ),
                  ),
                ),
                if (episode != null || rating is num && rating > 0)
                  Positioned(
                    left: 6,
                    bottom: 6,
                    right: 6,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .82),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                episode != null
                                    ? Icons.play_arrow_rounded
                                    : Icons.star_rounded,
                                size: 16,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  episode != null
                                      ? (time is int && time >= 60
                                            ? '${time ~/ 60} мин'
                                            : 'Смотреть')
                                      : (rating as num).toStringAsFixed(1),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelMedium,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              titleOf(item),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
            if (caption.isNotEmpty)
              Text(
                caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: episode == null
                      ? theme.colorScheme.onSurfaceVariant
                      : theme.colorScheme.primary,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
