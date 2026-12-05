import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../shared/anime_record.dart';
import '../../shared/widgets/anime_cover.dart';
import '../../shared/widgets/anime_summary_card.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/loading_skeleton.dart';
import '../../shared/widgets/query_view.dart';
import '../library/collections.dart';
import '../player/playback_sources.dart';
import '../player/player_route.dart';
import 'episode_browser.dart';

class AnimeDetailsPage extends StatefulWidget {
  const AnimeDetailsPage(this.core, this.id, {super.key});
  final CoreCall core;
  final int id;
  @override
  State<AnimeDetailsPage> createState() => _DetailsState();
}

class _DetailsState extends State<AnimeDetailsPage> {
  int revision = 0;
  bool busy = false;
  Future<void> change(String group, bool add) async {
    setState(() => busy = true);
    try {
      await widget.core('change', {
        'collection': group,
        'add': add,
        'id': widget.id,
      });
      libraryRevision.value++;
      if (mounted) setState(() => revision++);
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const PageHeader('Об аниме'),
    body: QueryView(
      key: ValueKey(widget.id),
      revision: revision,
      loading: const DetailsSkeleton(),
      (onCached) =>
          loadCore(widget.core, 'details', {'id': widget.id}, onCached),
      (data) {
        final anime = data as RecordData;
        final sources = playbackSources(anime);
        final order = rows(anime['viewing_order'] ?? []);
        return DefaultTabController(
          length: 3,
          initialIndex: 1,
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                const TabBar(
                  tabs: [
                    Tab(text: 'Порядок'),
                    Tab(text: 'Описание'),
                    Tab(text: 'Серии'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      viewingOrder(order),
                      overview(
                        anime,
                        canPlay: sources.isNotEmpty || hasAnilibria(anime),
                      ),
                      EpisodeBrowser(
                        core: widget.core,
                        anime: anime,
                        sources: sources,
                        onPlaybackClosed: () => setState(() => revision++),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget viewingOrder(List<RecordData> order) {
    if (order.isEmpty) {
      return const Center(child: Text('Порядок просмотра пока недоступен'));
    }
    return ListView.builder(
      key: const PageStorageKey('viewing-order'),
      padding: const EdgeInsets.symmetric(vertical: 12),
      itemCount: order.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              'Порядок просмотра',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          );
        }
        final related = order[index - 1];
        final id = related['anime_id'];
        return AnimeSummaryCard(
          related,
          onTap: id is int && id > 0 && id != widget.id
              ? () => Navigator.pushNamed(context, '/anime/$id')
              : null,
        );
      },
    );
  }

  Widget overview(RecordData anime, {required bool canPlay}) {
    final status = _WatchStatus.fromCode(anime['status']);
    final favorite = anime['favorite'] == true;
    final metadata = [
      anime['type']?['name'],
      if ((anime['year'] ?? 0) > 0) anime['year'],
      anime['anime_status']?['title'],
      if ((anime['rating']?['average'] ?? 0) > 0)
        '★ ${(anime['rating']['average'] as num).toStringAsFixed(1)}',
    ].where((v) => v != null && v != '').join(' · ');
    final genres = rows(anime['genres'] ?? [])
        .map((g) => g['title'])
        .whereType<String>()
        .join(', ');
    return ListView(
      key: const PageStorageKey('anime-overview'),
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 140, child: AnimeCover(anime)),
            if (metadata.isNotEmpty || genres.isNotEmpty) ...[
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (metadata.isNotEmpty) Text(metadata),
                    if (metadata.isNotEmpty && genres.isNotEmpty)
                      const SizedBox(height: 8),
                    if (genres.isNotEmpty) Text(genres),
                  ],
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        Text(titleOf(anime), style: Theme.of(context).textTheme.headlineSmall),
        FilledButton.icon(
          icon: const Icon(Icons.play_arrow),
          label: Text(
            anime['save_data'] == null ? 'Смотреть' : 'Продолжить просмотр',
          ),
          onPressed: canPlay
              ? () async {
                  await openPlayer(context, widget.core, anime);
                  if (mounted) setState(() => revision++);
                }
              : null,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _WatchStatusSelect(
                status: status,
                onChanged: busy
                    ? null
                    : (value) {
                        if (value == null || value == status) return;
                        final collection = value.collection;
                        if (collection != null) {
                          change(collection, true);
                        } else if (status.collection case final active?) {
                          change(active, false);
                        }
                      },
              ),
            ),
            const SizedBox(width: 8),
            _FavoriteButton(
              selected: favorite,
              onPressed: busy ? null : () => change('favorites', !favorite),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(anime['description'] ?? ''),
      ],
    );
  }
}

enum _WatchStatus {
  unwatched(0, null, Color(0xff9ca3af)),
  planned(1, 'planned', Color(0xff3b82f6)),
  watching(2, 'watching', Color(0xff8b5cf6)),
  completed(3, 'completed', Color(0xff22c55e)),
  dropped(5, 'dropped', Color(0xffef4444));

  const _WatchStatus(this.code, this.collection, this.color);

  final int code;
  final String? collection;
  final Color color;

  String get label => groups[collection] ?? 'Не смотрел';

  static _WatchStatus fromCode(Object? code) => values.firstWhere(
    (status) => status.code == code,
    orElse: () => unwatched,
  );
}

class _WatchStatusSelect extends StatelessWidget {
  const _WatchStatusSelect({required this.status, required this.onChanged});

  final _WatchStatus status;
  final ValueChanged<_WatchStatus?>? onChanged;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 220),
    decoration: BoxDecoration(
      color: status.color.withValues(alpha: .10),
      border: Border.all(color: status.color.withValues(alpha: .55)),
      borderRadius: BorderRadius.circular(14),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<_WatchStatus>(
        value: status,
        onChanged: onChanged,
        isExpanded: true,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        borderRadius: BorderRadius.circular(14),
        icon: const Icon(Icons.expand_more_rounded),
        iconEnabledColor: status.color,
        items: [
          for (final option in _WatchStatus.values)
            DropdownMenuItem(
              value: option,
              child: Row(
                children: [
                  Icon(Icons.circle, size: 10, color: option.color),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(option.label, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class _FavoriteButton extends StatelessWidget {
  const _FavoriteButton({required this.selected, required this.onPressed});

  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton.outlined(
    tooltip: selected ? 'Убрать из избранного' : 'В избранное',
    isSelected: selected,
    onPressed: onPressed,
    icon: AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 360),
      transitionBuilder: (child, animation) => ScaleTransition(
        scale: Tween(
          begin: .65,
          end: 1.0,
        ).chain(CurveTween(curve: Curves.easeOutBack)).animate(animation),
        child: FadeTransition(opacity: animation, child: child),
      ),
      child: Icon(
        selected ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        key: ValueKey(selected),
        color: selected ? const Color(0xfff43f5e) : null,
      ),
    ),
  );
}
