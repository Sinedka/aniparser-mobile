import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'core.dart';
import 'catalog.dart' show rows, libraryRevision;

Future<void> openPlayer(
  BuildContext context,
  CoreCall core,
  RecordData anime,
) async {
  try {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (context.mounted)
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          settings: RouteSettings(name: '/watch/${anime['anime_id']}'),
          builder: (_) => Player(core, anime),
        ),
      );
  } finally {
    await SystemChrome.setPreferredOrientations([]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
}

class OpeningClock {
  OpeningClock.from(dynamic data, {Stopwatch? stopwatch})
    : elapsed = stopwatch ?? Stopwatch() {
    final startSeconds = double.tryParse('${data?['time']}');
    final length = double.tryParse('${data?['length']}');
    if (startSeconds != null &&
        length != null &&
        startSeconds >= 0 &&
        length > 0 &&
        (startSeconds + length).isFinite &&
        startSeconds + length < 86400) {
      start = Duration(milliseconds: (startSeconds * 1000).round());
      end = Duration(milliseconds: ((startSeconds + length) * 1000).round());
    }
  }
  Duration? start, end;
  bool dismissed = false;
  bool shown = false;
  final Stopwatch elapsed;
  bool get expired => elapsed.isRunning && remaining == 0 && !dismissed;
  Duration? takeTarget() {
    if (dismissed || !shown) return null;
    cancel();
    return end;
  }

  int get remaining => (5 - elapsed.elapsed.inSeconds).clamp(0, 5);
  bool update(VideoPlayerValue value, bool foreground) {
    final inside =
        !dismissed &&
        start != null &&
        value.position >= start! &&
        value.position < end! &&
        end! <= value.duration;
    if (!inside && shown) cancel();
    if (value.hasError) cancel();
    if (inside &&
        foreground &&
        value.isPlaying &&
        !value.isBuffering &&
        !dismissed) {
      shown = true;
      elapsed.start();
    } else {
      elapsed.stop();
      if (!inside) elapsed.reset();
    }
    return inside && shown && !dismissed;
  }

  void cancel() {
    dismissed = true;
    elapsed.stop();
  }
}

class Player extends StatefulWidget {
  const Player(this.core, this.anime, {super.key});
  final CoreCall core;
  final RecordData anime;
  @override
  State<Player> createState() => _PlayerState();
}

class _PlayerState extends State<Player> with WidgetsBindingObserver {
  late final sources = List<RecordData>.of(rows(widget.anime['players']));
  int source = 0, dub = 0, episode = 0, quality = 0, version = 0;
  double speed = 1;
  bool controls = true, foreground = true, leaving = false;
  List<RecordData> streams = [];
  VideoPlayerController? video;
  final sessionPositions = <(String, String, String), Duration>{};
  (String, String, String) get streamKey => (
    sources[source]['name'] as String,
    dubbers[dub]['name'] as String,
    current['number'] as String,
  );
  bool wasPlaying = false;
  final finishedOpenings = <String>{};
  OpeningClock opening = OpeningClock.from(null);
  bool hud = false;
  String? error, sheet;
  Timer? hideTimer, saveTimer;
  Future<void> pendingSave = Future.value();
  RecordData? get saved => widget.anime['save_data'] as RecordData?;
  List<RecordData> get dubbers => rows(sources[source]['dubbers']);
  List<RecordData> get episodes => rows(dubbers[dub]['episodes']);
  RecordData get current => episodes[episode];
  int get id => widget.anime['anime_id'];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    prepare();
    saveTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (video?.value.isPlaying == true) save();
    });
  }

  Future<void> prepare() async {
    final alias = widget.anime['remote_ids']?['anilibria_alias'];
    if (alias is String && alias.isNotEmpty) {
      sources.add({
        'name': 'AniLibria',
        'dubbers': [
          {'name': 'AniLibria', 'episodes': <RecordData>[]},
        ],
      });
    }
    if (sources.isEmpty) {
      setState(() => error = 'Нет доступных источников');
      return;
    }
    source = matching(sources, 'name', saved?['player']);
    dub = matching(dubbers, 'name', saved?['dubber']);
    await load(resumeSaved: true);
  }

  int matching(List<RecordData> list, String field, dynamic value) {
    final i = list.indexWhere((r) => r[field] == value);
    return i < 0 ? 0 : i;
  }

  Future<void> save() {
    final value = video?.value;
    if (value == null || !value.isInitialized) return pendingSave;
    sessionPositions[streamKey] = value.position;
    final data = {
      'id': id,
      'player': sources[source]['name'],
      'dubber': dubbers[dub]['name'],
      'episode': current['number'],
      'time': value.position.inSeconds,
    };
    pendingSave = pendingSave.then((_) async {
      try {
        await widget.core('progress', data);
      } catch (e) {
        if (mounted)
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Прогресс: $e')));
      }
    });
    return pendingSave;
  }

  Future<void> load({
    bool resumeSaved = false,
    Duration position = Duration.zero,
    bool qualityOnly = false,
    bool autoplay = true,
    String? matchEpisode,
  }) async {
    final generation = ++version;
    bool alive() => mounted && generation == version && !leaving;
    opening.elapsed.stop();
    wasPlaying = false;
    final old = video;
    video = null;
    old?.removeListener(tick);
    await old?.dispose();
    if (!alive()) return;
    setState(() {
      error = null;
      sheet = null;
      controls = true;
      hud = false;
    });
    try {
      if (episodes.isEmpty && sources[source]['name'] == 'AniLibria') {
        final data = await widget.core('anilibria', {'id': id});
        if (!alive()) return;
        dubbers[dub]['episodes'] = [
          for (final ep in rows(data['episodes']))
            if (rows(ep['qualities']).isNotEmpty && ep['ordinal'] != null)
              {...ep, 'number': '${ep['ordinal']}'},
        ];
      }
      if (episodes.isEmpty) throw StateError('Серии не найдены');
      if (matchEpisode != null)
        episode = matching(episodes, 'number', matchEpisode);
      if (!qualityOnly) position = sessionPositions[streamKey] ?? Duration.zero;
      if (resumeSaved &&
          saved?['player'] == sources[source]['name'] &&
          saved?['dubber'] == dubbers[dub]['name']) {
        episode = matching(episodes, 'number', saved?['episode']);
        if (current['number'] == saved?['episode'])
          position = Duration(seconds: saved?['time'] ?? 0);
      }
      if (!qualityOnly) {
        opening.cancel();
        opening = OpeningClock.from(current['skips']?['opening']);
        if (finishedOpenings.contains(current['number'])) opening.cancel();
        final options =
            current['qualities'] ??
            await widget.core('streams', {'iframe': current['iframe_url']});
        if (!alive()) return;
        streams = rows(options);
        quality = 0;
      }
      if (streams.isEmpty) throw StateError('Нет доступных потоков');
      final next = VideoPlayerController.networkUrl(
        Uri.parse(streams[quality]['url']),
      );
      video = next;
      await next.initialize();
      if (!alive()) return;
      if (position > Duration.zero && position < next.value.duration)
        await next.seekTo(position);
      if (!alive()) return;
      await next.setPlaybackSpeed(speed);
      if (!alive()) return;
      next.addListener(tick);
      if (foreground && autoplay) await next.play();
      if (!alive()) return;
      await widget.core('change', {
        'collection': 'history',
        'id': id,
        'add': true,
      });
      libraryRevision.value++;
      if (alive()) showControls();
    } catch (e) {
      if (alive()) setState(() => error = 'Не удалось открыть серию\n$e');
    }
  }

  void tick() {
    final v = video?.value;
    if (!mounted || leaving || v == null) return;
    if (wasPlaying && !v.isPlaying && v.isInitialized) save();
    wasPlaying = v.isPlaying;
    hud = opening.update(v, foreground);
    if (opening.dismissed) finishedOpenings.add(current['number']);
    if (hud && opening.expired) skip();
    setState(() {});
  }

  void skip() {
    if (!hud || opening.dismissed) return;
    finishedOpenings.add(current['number']);
    final end = opening.takeTarget();
    hud = false;
    if (end != null) video?.seekTo(end);
  }

  void showControls() {
    hideTimer?.cancel();
    setState(() => controls = true);
    hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && sheet == null && video?.value.isPlaying == true)
        setState(() => controls = false);
    });
  }

  Future<void> switchTo({
    int? player,
    int? voice,
    int? ep,
    int? variant,
  }) async {
    final previousNumber = episodes.isEmpty
        ? null
        : current['number'] as String?;
    final autoplay = variant == null || video?.value.isPlaying == true;
    final position = video?.value.position ?? Duration.zero;
    save();
    if (player != null) {
      source = player;
      dub = 0;
      episode = 0;
    }
    if (voice != null) {
      dub = voice;
      episode = 0;
    }
    if (ep != null) episode = ep;
    if (variant != null) quality = variant;
    await load(
      qualityOnly: variant != null,
      matchEpisode: player != null || voice != null ? previousNumber : null,
      autoplay: autoplay,
      position: variant != null ? position : Duration.zero,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground) {
      opening.elapsed.stop();
      video?.pause();
      save();
    }
  }

  Future<void> exit() async {
    if (leaving) return;
    if (sheet != null) {
      setState(() => sheet = null);
      showControls();
      return;
    }
    leaving = true;
    version++;
    opening.cancel();
    hideTimer?.cancel();
    saveTimer?.cancel();
    await video?.pause();
    await save();
    if (mounted) {
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
    }
  }

  @override
  void dispose() {
    version++;
    hideTimer?.cancel();
    saveTimer?.cancel();
    opening.cancel();
    WidgetsBinding.instance.removeObserver(this);
    video?.removeListener(tick);
    video?.dispose();
    super.dispose();
  }

  void seek(int seconds) {
    final v = video?.value;
    if (v == null) return;
    video?.seekTo(
      Duration(
        milliseconds: (v.position.inMilliseconds + seconds * 1000).clamp(
          0,
          v.duration.inMilliseconds,
        ),
      ),
    );
    showControls();
  }

  String timeLabel(Duration value) {
    final seconds = (value.inSeconds % 60).toString().padLeft(2, '0');
    return '${value.inMinutes}:$seconds';
  }

  Widget menu() {
    ListTile option(String text, VoidCallback fn, {bool selected = false}) =>
        ListTile(
          title: Text(text),
          onTap: fn,
          selected: selected,
          trailing: selected ? const Icon(Icons.check) : null,
        );
    return Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: const Color(0xff141414),
        child: SizedBox(
          width: 280,
          child: ListView(
            children: [
              ListTile(
                title: Text(sheet!),
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: exit,
                ),
              ),
              if (sheet == 'Настройки')
                for (final name in [
                  'Качество',
                  'Скорость',
                  'Источник',
                  'Озвучка',
                ])
                  option(name, () => setState(() => sheet = name)),
              if (sheet == 'Скорость')
                for (final rate in [.5, .75, 1.0, 1.25, 1.5, 2.0])
                  option('$rate×', () {
                    speed = rate;
                    video?.setPlaybackSpeed(rate);
                    setState(() => sheet = null);
                    showControls();
                  }),
              if (sheet == 'Качество')
                for (var i = 0; i < streams.length; i++)
                  option(
                    '${streams[i]['quality']}',
                    () => switchTo(variant: i),
                    selected: i == quality,
                  ),
              if (sheet == 'Источник')
                for (var i = 0; i < sources.length; i++)
                  option(
                    sources[i]['name'],
                    () => switchTo(player: i),
                    selected: i == source,
                  ),
              if (sheet == 'Озвучка')
                for (var i = 0; i < dubbers.length; i++)
                  option(
                    dubbers[i]['name'],
                    () => switchTo(voice: i),
                    selected: i == dub,
                  ),
              if (sheet == 'Серии')
                for (var i = 0; i < episodes.length; i++)
                  option(
                    'Серия ${episodes[i]['number']}',
                    () => switchTo(ep: i),
                    selected: i == episode,
                  ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = video?.value;
    final ready = v?.isInitialized == true;
    final episodesAvailable = sources.isNotEmpty && episodes.isNotEmpty;
    return PopScope(
      canPop: leaving,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) exit();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: OrientationBuilder(
          builder: (_, orientation) {
            if (orientation == Orientation.portrait)
              return const SizedBox.expand();
            return Stack(
              fit: StackFit.expand,
              children: [
                if (ready)
                  Center(
                    child: AspectRatio(
                      aspectRatio: v!.aspectRatio,
                      child: VideoPlayer(video!),
                    ),
                  ),
                if (error == null && (!ready || v!.isBuffering))
                  const Center(child: CircularProgressIndicator()),
                Row(
                  children: [
                    for (final delta in [-10, 10])
                      Expanded(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onDoubleTap: () => seek(delta),
                          onTap: () {
                            if (controls) {
                              setState(() => controls = false);
                            } else {
                              showControls();
                            }
                          },
                        ),
                      ),
                  ],
                ),
                if (error != null || v?.hasError == true)
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          error ?? 'Ошибка воспроизведения',
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        TextButton(
                          onPressed: () => load(),
                          child: const Text('Повторить'),
                        ),
                        if (sources.length > 1)
                          TextButton(
                            onPressed: () => setState(() => sheet = 'Источник'),
                            child: const Text('Выбрать источник'),
                          ),
                      ],
                    ),
                  ),
                if (controls || !ready)
                  Align(
                    alignment: Alignment.topLeft,
                    child: SafeArea(
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: exit,
                            icon: const Icon(Icons.arrow_back),
                          ),
                          Expanded(
                            child: Text(
                              episodesAvailable
                                  ? '${widget.anime['title']} · Серия ${current['number']}'
                                  : widget.anime['title'],
                              maxLines: 1,
                            ),
                          ),
                          if (ready)
                            IconButton(
                              onPressed: () => setState(() => sheet = 'Серии'),
                              tooltip: 'Серии',
                              icon: const Icon(Icons.playlist_play),
                            ),
                          if (ready)
                            IconButton(
                              onPressed: () =>
                                  setState(() => sheet = 'Настройки'),
                              tooltip: 'Настройки плеера',
                              icon: const Icon(Icons.settings),
                            ),
                        ],
                      ),
                    ),
                  ),
                if (ready && controls && error == null && !v!.hasError)
                  Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          onPressed: episode > 0
                              ? () => switchTo(ep: episode - 1)
                              : null,
                          tooltip: 'Предыдущая серия',
                          icon: const Icon(Icons.skip_previous),
                        ),
                        IconButton(
                          iconSize: 46,
                          tooltip: v.isPlaying ? 'Пауза' : 'Воспроизвести',
                          onPressed: () {
                            v.isPlaying ? video?.pause() : video?.play();
                            showControls();
                          },
                          icon: Icon(
                            v.isPlaying ? Icons.pause : Icons.play_arrow,
                          ),
                        ),
                        IconButton(
                          onPressed: episode + 1 < episodes.length
                              ? () => switchTo(ep: episode + 1)
                              : null,
                          tooltip: 'Следующая серия',
                          icon: const Icon(Icons.skip_next),
                        ),
                      ],
                    ),
                  ),
                if (ready && controls)
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Text(timeLabel(v!.position)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: VideoProgressIndicator(
                                video!,
                                allowScrubbing: true,
                                colors: const VideoProgressColors(
                                  playedColor: Color(0xff1ed760),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(timeLabel(v.duration)),
                          ],
                        ),
                      ),
                    ),
                  ),
                if (hud && sheet == null)
                  Positioned(
                    right: 20,
                    bottom: 44,
                    child: Material(
                      color: const Color(0xff141414),
                      child: Row(
                        children: [
                          TextButton(
                            onPressed: skip,
                            child: Text(
                              'Пропустить опенинг · ${opening.remaining}',
                            ),
                          ),
                          IconButton(
                            tooltip: 'Отменить пропуск',
                            onPressed: () => setState(() {
                              finishedOpenings.add(current['number']);
                              opening.cancel();
                              hud = false;
                            }),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (sheet != null) ...[
                  GestureDetector(
                    onTap: exit,
                    child: const ColoredBox(color: Colors.black54),
                  ),
                  menu(),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
