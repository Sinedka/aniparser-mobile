import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../anime_record.dart';
import 'anime_cover.dart';

class AnimeSummaryCard extends StatelessWidget {
  const AnimeSummaryCard(this.item, {super.key, required this.onTap});

  final RecordData item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final type = item['type']?['name'] as String?;
    final year = item['year'] as int?;
    final status = item['anime_status']?['title'] as String?;
    final metadata = [
      if (type != null && type.isNotEmpty) type,
      if (year != null && year > 0) '$year',
      if (status != null && status.isNotEmpty) status,
    ].join(' · ');
    final rating = item['rating']?['average'] as num? ?? 0;
    final views = item['views'] as int? ?? 0;
    final save = item['save_data'] as RecordData?;
    final episode = save?['episode'];
    final progress = episode == null
        ? null
        : 'Серия $episode · ${Duration(seconds: save?['time'] as int? ?? 0).inMinutes} мин';
    final detailStyle = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final showMetrics = rating > 0 || views > 0;
    final posterWidth = (MediaQuery.sizeOf(context).width * .24).clamp(
      72.0,
      92.0,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: theme.cardColor,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: posterWidth, child: AnimeCover(item)),
                Expanded(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: posterWidth * 7 / 5,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                titleOf(item),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium,
                              ),
                              if (metadata.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(metadata, style: detailStyle),
                              ],
                              if (progress != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  progress,
                                  style: detailStyle?.copyWith(
                                    color: colors.primary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          if (showMetrics)
                            Column(
                              children: [
                                const Divider(height: 16),
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: Wrap(
                                    spacing: 12,
                                    runSpacing: 4,
                                    alignment: WrapAlignment.end,
                                    children: [
                                      if (rating > 0)
                                        _Metric(
                                          icon: Icons.star_rounded,
                                          value: rating.toStringAsFixed(2),
                                          label: 'Рейтинг',
                                          color: colors.primary,
                                        ),
                                      if (views > 0)
                                        _Metric(
                                          icon: Icons.visibility_outlined,
                                          value: _compactViews(views),
                                          spokenValue: '$views',
                                          label: 'Просмотры',
                                          color: colors.onSurfaceVariant,
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _compactViews(int views) {
  const units = ['тыс.', 'млн', 'млрд', 'трлн'];
  var amount = views.toDouble();
  var unit = -1;
  while (amount >= 999.95 && unit < units.length - 1) {
    amount /= 1000;
    unit++;
  }
  if (unit < 0) return '$views';

  final tenths = (amount * 10).round();
  final remainder = tenths % 10;
  final number = remainder == 0
      ? '${tenths ~/ 10}'
      : '${tenths ~/ 10},$remainder';
  return '$number ${units[unit]}';
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.icon,
    required this.value,
    required this.label,
    required this.color,
    this.spokenValue,
  });

  final IconData icon;
  final String value, label;
  final String? spokenValue;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label, ${spokenValue ?? value}',
    excludeSemantics: true,
    child: Text.rich(
      TextSpan(
        children: [
          WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: Icon(icon, size: 16, color: color),
          ),
          TextSpan(text: ' $value'),
        ],
      ),
      style: Theme.of(context).textTheme.labelLarge?.copyWith(color: color),
    ),
  );
}
