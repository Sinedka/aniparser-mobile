import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/anime_record.dart';
import '../../shared/widgets/anime_cover.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/loading_skeleton.dart';
import '../../shared/widgets/query_view.dart';

String date(dynamic timestamp, {bool day = false}) {
  if (timestamp is! int || timestamp <= 0 || timestamp > 8640000000000)
    return day ? 'Без даты' : '—';
  final dt = DateTime.fromMillisecondsSinceEpoch(timestamp * 1000);
  String pad(int n) => n.toString().padLeft(2, '0');
  final d = '${pad(dt.day)}.${pad(dt.month)}.${dt.year}';
  return day ? d : '$d ${pad(dt.hour)}:${pad(dt.minute)}';
}

class SchedulePage extends StatelessWidget {
  const SchedulePage(this.core, {super.key});
  final CoreCall core;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const PageHeader('Расписание'),
    body: QueryView(
      (onCached) => loadCore(core, 'feed', {}, onCached),
      (data) {
        int sortTime(RecordData r) {
          final t = r['episodes']?['next_date'] as int?;
          return t != null && t > 0 ? t : 9000000000000;
        }

        final items = rows(data).toList()
          ..sort((a, b) => sortTime(a).compareTo(sortTime(b)));
        if (items.isEmpty) return const Center(child: Text('Расписание пусто'));
        final now = DateTime.now();
        final today = DateUtils.dateOnly(now);
        String label(String day) {
          for (final (n, text) in [
            (0, 'Сегодня'),
            (1, 'Завтра'),
            (-1, 'Вчера'),
          ]) {
            final offset = DateUtils.addDaysToDate(today, n);
            if (day == date(offset.millisecondsSinceEpoch ~/ 1000, day: true))
              return '$text · $day';
          }
          return day;
        }

        final colors = Theme.of(context).colorScheme;
        final styles = Theme.of(context).textTheme;
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          itemBuilder: (_, index) {
            final item = items[index];
            final ep = item['episodes'] as RecordData? ?? {};
            final day = date(ep['next_date'], day: true);
            final header =
                index == 0 ||
                day !=
                    date(items[index - 1]['episodes']?['next_date'], day: true);
            String count(dynamic n) => n is int && n > 0 ? '$n' : '?';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (header)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      label(day),
                      style: styles.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.pushNamed(
                      context,
                      '/anime/${item['anime_id']}',
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          SizedBox(width: 62, child: AnimeCover(item)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  titleOf(item),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: styles.titleMedium,
                                ),
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (day != 'Без даты')
                                      Semantics(
                                        label: 'Время выхода',
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              Icons.schedule,
                                              size: 16,
                                              color: colors.primary,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              date(ep['next_date'])
                                                  .split(' ')
                                                  .last,
                                              style: styles.labelLarge
                                                  ?.copyWith(
                                                    color: colors.primary,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    Text(
                                      'Серии ${count(ep['aired'])} / ${count(ep['count'])}',
                                      style: styles.bodySmall?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                                if (date(ep['prev_date']) != '—')
                                  Text(
                                    'Предыдущая · ${date(ep['prev_date'])}',
                                    style: styles.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right, size: 18),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
      loading: ListView.builder(
        itemCount: 6,
        itemBuilder: (_, _) => const RowSkeleton(),
      ),
    ),
  );
}
