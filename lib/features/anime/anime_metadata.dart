import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';

const _ratingSources = {
  'average': 'Я.Аниме',
  'kp_rating': 'Кинопоиск',
  'myanimelist_rating': 'MyAnimeList',
  'shikimori_rating': 'Шикимори',
  'worldart_rating': 'World Art',
  'anidub_rating': 'AniDub',
};

class AnimeMetadata extends StatelessWidget {
  const AnimeMetadata(this.anime, {required this.onStudioSelected, super.key});

  final RecordData anime;
  final void Function(int id, String title) onStudioSelected;

  String? _formatRating(Object? value) =>
      value is num && value.isFinite && value > 0
      ? value.toStringAsFixed(1)
      : null;

  @override
  Widget build(BuildContext context) {
    final type = anime['type']?['name'] as String? ?? '';
    final year = anime['year'] as num? ?? 0;
    final release = anime['anime_status'] as RecordData?;
    final releaseTitle = (release?['title'] as String? ?? '').trim();
    final (status, statusColor) = switch ((
      release?['alias'],
      releaseTitle.toLowerCase(),
    )) {
      ('released', _) || (_, 'вышел') => ('Вышел', const Color(0xff5bd891)),
      ('ongoing', _) || (_, 'онгоинг') => ('Онгоинг', const Color(0xff76b5ff)),
      ('announcement', _) || (_, 'анонс') => ('Анонс', const Color(0xffc7a2fa)),
      _ => (releaseTitle, null),
    };
    final releasePills = [
      if (status.isNotEmpty) _Pill(accent: statusColor, child: Text(status)),
      ..._catalogPills(rows(anime['studios'] ?? []), onStudioSelected),
    ];
    final rating = anime['rating'] as RecordData?;
    final average = _formatRating(rating?['average']);
    final scores = [
      for (final source in _ratingSources.entries)
        if (_formatRating(rating?[source.key]) case final score?)
          '${source.value} $score',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        if (type.isNotEmpty || year > 0)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              if (type.isNotEmpty)
                Flexible(
                  child: Tooltip(
                    message: type,
                    excludeFromSemantics: true,
                    child: _Pill(
                      child: Text(
                        type,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),
              if (year > 0) _Pill(child: Text(year.toString())),
            ],
          ),
        if (releasePills.isNotEmpty)
          Wrap(spacing: 6, runSpacing: 6, children: releasePills),
        if (scores.isNotEmpty)
          MenuAnchor(
            alignmentOffset: const Offset(0, 6),
            consumeOutsideTap: true,
            style: const MenuStyle(
              alignment: AlignmentDirectional.bottomStart,
              padding: WidgetStatePropertyAll(EdgeInsets.all(8)),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                ),
              ),
            ),
            menuChildren: [
              for (final score in scores)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _Pill(child: Text(score)),
                  ),
                ),
            ],
            builder: (context, controller, _) => Semantics(
              label: 'Оценка',
              button: true,
              expanded: controller.isOpen,
              child: _Pill(
                accent: const Color(0xffffc84d),
                onTap: () {
                  if (controller.isOpen) {
                    controller.close();
                  } else {
                    controller.open();
                  }
                },
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    const Icon(Icons.star_rounded, size: 16),
                    Flexible(child: Text(average ?? 'Оценки')),
                    Icon(
                      controller.isOpen ? Icons.expand_less : Icons.expand_more,
                      size: 16,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class AnimeGenres extends StatelessWidget {
  const AnimeGenres(this.anime, {required this.onSelected, super.key});

  final RecordData anime;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final pills = _catalogPills(
      rows(anime['genres'] ?? []),
      (id, _) => onSelected(id),
    );
    if (pills.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(spacing: 6, runSpacing: 6, children: pills),
    );
  }
}

List<_Pill> _catalogPills(
  List<RecordData> items,
  void Function(int id, String title) onSelected,
) => [
  for (final item in items)
    if (item['title'] case final String title when title.isNotEmpty)
      _Pill(
        onTap: switch (item['id']) {
          final int id when id > 0 => () => onSelected(id, title),
          _ => null,
        },
        child: Text(title),
      ),
];

class _Pill extends StatelessWidget {
  const _Pill({required this.child, this.accent, this.onTap});

  final Widget child;
  final Color? accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = theme.colorScheme.onSurface;
    final tint = accent ?? foreground;
    final ink = accent == null || theme.brightness == Brightness.dark
        ? tint
        : Color.lerp(tint, Colors.black, .5)!;
    final shape = StadiumBorder(
      side: BorderSide(
        color: tint.withValues(alpha: accent == null ? .18 : .58),
      ),
    );
    final contents = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: DefaultTextStyle(
        style: theme.textTheme.labelMedium!.copyWith(color: ink),
        child: IconTheme.merge(
          data: IconThemeData(color: ink),
          child: child,
        ),
      ),
    );
    return Material(
      color: Color.alphaBlend(
        tint.withValues(alpha: accent == null ? .08 : .17),
        theme.colorScheme.surface,
      ),
      shape: shape,
      child: onTap == null
          ? contents
          : InkWell(customBorder: shape, onTap: onTap, child: contents),
    );
  }
}
