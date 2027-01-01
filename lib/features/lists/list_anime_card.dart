import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/widgets/anime_cover.dart';

class ListAnimeCard extends StatelessWidget {
  const ListAnimeCard(this.item, this.details, {super.key, this.rank});
  final RecordData item;
  final Future<RecordData> details;
  final int? rank;

  @override
  Widget build(BuildContext context) => FutureBuilder<RecordData>(
    future: details,
    builder: (context, snapshot) {
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final anime = snapshot.data ?? const <String, dynamic>{};
      final note = (item['note'] as String? ?? '').trim();
      final description = note.isNotEmpty
          ? note
          : (anime['description'] as String? ?? '').trim();
      final score = anime['rating']?['average'] as num? ?? 0;
      final metadata = [
        if (anime['type']?['name'] case final String type when type.isNotEmpty)
          type,
        if (anime['year'] case final num year when year > 0) '$year',
      ].join(' · ');
      final genres = rows(anime['genres'] ?? [])
          .map((g) => g['title'])
          .whereType<String>()
          .take(3)
          .join(' · ');
      final accent = switch (rank) {
        1 => const Color(0xffffce66),
        2 => const Color(0xffc7d7e9),
        3 => const Color(0xffefa87b),
        _ => colors.primary,
      };
      return Card(
        margin: const EdgeInsets.only(bottom: 14),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
            color: accent.withValues(alpha: (rank ?? 4) <= 3 ? .32 : .08),
          ),
        ),
        child: InkWell(
          onTap: () =>
              Navigator.pushNamed(context, '/anime/${item["anime_id"]}'),
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [accent.withValues(alpha: .085), Colors.transparent],
                stops: const [0, .68],
              ),
            ),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: (MediaQuery.sizeOf(context).width * .265).clamp(
                        78.0,
                        116.0,
                      ),
                      child: Stack(
                        children: [
                          AnimeCover({...anime, 'anime_id': item['anime_id']}),
                          if (rank != null)
                            Positioned(
                              left: 0,
                              top: 0,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: accent,
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(13),
                                    bottomRight: Radius.circular(13),
                                  ),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                child: Text(
                                  '#$rank',
                                  semanticsLabel: 'Место $rank',
                                  style: const TextStyle(
                                    color: Colors.black,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            anime['title'] ?? item['title'],
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              height: 1.26,
                            ),
                          ),
                          if (metadata.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                metadata,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          if (score > 0)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.star_rounded,
                                    size: 18,
                                    color: Color(0xffffce66),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    score.toStringAsFixed(1),
                                    style: theme.textTheme.labelLarge?.copyWith(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (genres.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                genres,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Row(
                      children: [
                        Icon(
                          Icons.edit_note_rounded,
                          size: 18,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            'От автора',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (description.isNotEmpty)
                  _Description(description)
                else if (snapshot.connectionState != ConnectionState.done)
                  const LinearProgressIndicator(minHeight: 2)
                else
                  Text(
                    'Описание пока недоступно',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _Description extends StatefulWidget {
  const _Description(this.text);
  final String text;
  @override
  State<_Description> createState() => _DescriptionState();
}

class _DescriptionState extends State<_Description> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium!.copyWith(
      height: 1.48,
      color: theme.colorScheme.onSurface.withValues(alpha: .84),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final measure = TextPainter(
          text: TextSpan(text: widget.text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 4,
        )..layout(maxWidth: box.maxWidth);
        final overflow = measure.didExceedMaxLines;
        measure.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.text,
              style: style,
              maxLines: expanded ? null : 4,
              overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
            ),
            if (overflow)
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  alignment: Alignment.centerLeft,
                ),
                onPressed: () => setState(() => expanded = !expanded),
                icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
                label: Text(expanded ? 'Свернуть' : 'Читать полностью'),
              ),
          ],
        );
      },
    );
  }
}
