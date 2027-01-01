import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../lists/lists_page.dart';
import '../lists/list_api.dart';
import '../../core/failure_message.dart';
import '../downloads/download_queue.dart';
import '../downloads/downloads_page.dart';
import '../../shared/anime_record.dart';
import '../../shared/widgets/anime_cover.dart';
import '../../shared/widgets/effects.dart';
import '../../shared/widgets/anime_summary_card.dart';
import '../../shared/widgets/page_header.dart';
import '../../shared/widgets/loading_skeleton.dart';
import '../../shared/widgets/query_view.dart';
import '../library/collections.dart';
import '../player/playback_sources.dart';
import '../player/player_route.dart';
import 'anime_metadata.dart';
import '../account/friends_page.dart';
import 'episode_browser.dart';
import 'episode_alerts.dart';
import 'studio_anime_page.dart';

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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              failureMessage(
                e,
                'Не удалось изменить список. Повторите попытку.',
              ),
            ),
          ),
        );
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
        final downloaded =
            DownloadScope.of(context)?.forAnime(widget.id).isNotEmpty ?? false;
        final sources = playbackSources(anime);
        final order = rows(anime['viewing_order'] ?? []);
        return DefaultTabController(
          length: 3,
          initialIndex: 1,
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                TabBar(
                  isScrollable:
                      MediaQuery.sizeOf(context).width <
                      MediaQuery.textScalerOf(context).scale(315),
                  tabAlignment:
                      MediaQuery.sizeOf(context).width <
                          MediaQuery.textScalerOf(context).scale(315)
                      ? TabAlignment.center
                      : TabAlignment.fill,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 8),
                  tabs: const [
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
                        sources: sources,
                        canPlay: downloaded || sources.isNotEmpty,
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

  Widget overview(
    RecordData anime, {
    required bool canPlay,
    required List<RecordData> sources,
  }) {
    final status = WatchStatus.fromCode(anime['status']);
    final favorite = anime['favorite'] == true;
    final background = Theme.of(context).scaffoldBackgroundColor;
    final accent = Theme.of(context).colorScheme.primary;
    final simple =
        MediaQuery.highContrastOf(context) ||
        MediaQuery.disableAnimationsOf(context);
    return Stack(
      children: [
        if (!simple)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 300,
            child: IgnorePointer(
              child: ExcludeSemantics(
                child: RepaintBoundary(
                  child: ClipRect(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ImageFiltered(
                          imageFilter: ImageFilter.blur(
                            sigmaX: 28,
                            sigmaY: 28,
                            tileMode: TileMode.clamp,
                          ),
                          child: AnimeCover(anime, showStatus: false),
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                background.withValues(alpha: .58),
                                background.withValues(alpha: .8),
                                background,
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        AmbientSurface(
          child: Entrance(
            revision: widget.id,
            child: ListView(
              key: const PageStorageKey('anime-overview'),
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: (MediaQuery.sizeOf(context).width * .34).clamp(
                        94.0,
                        140.0,
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: .4),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: AnimeCover(anime),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: AnimeMetadata(
                        anime,
                        onStudioSelected: (id, name) => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => OfflineGate(
                              child: StudioAnimePage(widget.core, id, name),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  titleOf(anime),
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.45,
                  ),
                ),
                if (anime['save_data']?['episode'] case final String episode)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      [
                        'Серия $episode',
                        if (anime['save_data']?['time'] case final int t
                            when t >= 60)
                          '${t ~/ 60} мин',
                      ].join(' · '),
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: canPlay
                        ? LinearGradient(
                            colors: [
                              Color.lerp(accent, Colors.white, .18)!,
                              accent,
                              Color.lerp(accent, background, .12)!,
                            ],
                          )
                        : null,
                    boxShadow: canPlay
                        ? [
                            BoxShadow(
                              color: accent.withValues(alpha: .18),
                              blurRadius: 20,
                              offset: const Offset(0, 5),
                            ),
                          ]
                        : null,
                  ),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(
                      anime['save_data'] == null
                          ? 'Смотреть'
                          : 'Продолжить просмотр',
                    ),
                    onPressed: canPlay
                        ? () async {
                            await openPlayer(context, widget.core, anime);
                            if (mounted) setState(() => revision++);
                          }
                        : null,
                  ),
                ),
                const SizedBox(height: 8),
                AnimeGenres(
                  anime,
                  onSelected: (id) =>
                      Navigator.pushNamed(context, '/search?genre=$id'),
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
                                } else if (status.collection
                                    case final active?) {
                                  change(active, false);
                                }
                              },
                      ),
                    ),
                    const SizedBox(width: 8),
                    EpisodeAlertButton(
                      key: ValueKey(widget.id),
                      id: widget.id,
                      title: titleOf(anime),
                      sources: sources,
                    ),
                    const SizedBox(width: 4),
                    _FavoriteButton(
                      selected: favorite,
                      onPressed: busy
                          ? null
                          : () => change('favorites', !favorite),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if ((anime['description'] as String?)?.trim().isNotEmpty ==
                    true)
                  Text(
                    anime['description'],
                    style: Theme.of(context).textTheme.bodyMedium
                        ?.copyWith(height: 1.55),
                  )
                else
                  const Text('Описание пока недоступно'),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => recommendAnime(
                    context,
                    widget.core,
                    widget.id,
                    titleOf(anime),
                  ),
                  icon: const Icon(Icons.send_outlined),
                  label: const Text('Посоветовать другу'),
                ),
                OutlinedButton.icon(
                  onPressed: () => showListPage<void>(
                    context,
                    ListsPage(
                      widget.core,
                      mine: true,
                      add: {
                        'anime_id': widget.id,
                        'title': titleOf(anime),
                        'note': '',
                      },
                    ),
                  ),
                  icon: const Icon(Icons.playlist_add),
                  label: const Text('Добавить в топ или список'),
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _WatchStatusSelect extends StatelessWidget {
  const _WatchStatusSelect({required this.status, required this.onChanged});

  final WatchStatus status;
  final ValueChanged<WatchStatus?>? onChanged;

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
      child: DropdownButton<WatchStatus>(
        value: status,
        onChanged: onChanged,
        isExpanded: true,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        borderRadius: BorderRadius.circular(14),
        icon: const Icon(Icons.expand_more_rounded),
        iconEnabledColor: status.color,
        items: [
          for (final option in WatchStatus.values)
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
