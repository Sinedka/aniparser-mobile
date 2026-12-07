import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../core/core_api.dart';
import '../../diagnostics/journal.dart';
import '../library/collections.dart';
import 'episode_controls.dart';
import 'episode_selection_panel.dart';
import 'opening_clock.dart';
import 'opening_prompt.dart';
import 'playback_sources.dart';
import 'player_preferences.dart';
import 'player_seek_gestures.dart';
import 'player_timeline.dart';
import 'video_buffer_setting.dart';

class PlayerPage extends StatefulWidget {
  const PlayerPage(
    this.core,
    this.anime, {
    super.key,
    this.availableSources,
    this.selection,
  });
  final CoreCall core;
  final RecordData anime;
  final List<RecordData>? availableSources;
  final PlaybackSelection? selection;
  @override
  State<PlayerPage> createState() => _PlayerState();
}

class _PlayerState extends State<PlayerPage> with WidgetsBindingObserver {
  static const pipChannel = OptionalMethodChannel('aniparser/player_pip');
  static const screenChannel = OptionalMethodChannel('aniparser/player_screen');
  static const openingSettings = 'Пропуск опенинга';
  static const seekSettings = 'Перемотка двойным тапом';
  static const episodeMenu = 'Серии';
  static const voiceMenu = 'Озвучка';
  static const sourceMenu = 'Плеер';

  late final sources = widget.availableSources ?? playbackSources(widget.anime);
  int source = 0, dub = 0, episode = 0, quality = 0, version = 0;
  PlayerPreferences preferences = const PlayerPreferences();
  Timer? nextEpisodeTimer;
  int? nextEpisodeSeconds;
  bool completionHandled = false;
  int? bufferDraft;
  bool savingBuffer = false;
  bool controls = true, foreground = true, leaving = false;
  bool pictureInPicture = false, resumePlayback = false;
  bool keepScreenOn = false;
  double? pipAspectRatio;
  List<RecordData> streams = [];
  VideoPlayerController? video;
  Duration? tapSeekPosition;
  bool controlsHiddenAfterSeek = false;
  Object? tapSeekRequest;
  Future<void> tapSeekQueue = Future.value();
  final sessionPositions = <(String, String, String), Duration>{};
  (String, String, String) get streamKey => (
    sources[source]['name'] as String,
    dubbers[dub]['name'] as String,
    current['number'] as String,
  );
  bool wasPlaying = false;
  bool videoErrorLogged = false;
  Stopwatch? buffering;
  final finishedOpenings = <String>{};
  OpeningClock opening = OpeningClock.from(null);
  bool hud = false;
  String? error, sheet;
  Timer? hideTimer, saveTimer;
  Future<void> pendingSave = Future.value();
  RecordData? get saved => widget.anime['save_data'] as RecordData?;
  List<RecordData> get dubbers =>
      sources.isEmpty ? const [] : rows(sources[source]['dubbers']);
  List<RecordData> get episodes =>
      dubbers.isEmpty ? const [] : rows(dubbers[dub]['episodes']);
  RecordData get current => episodes[episode];
  int get id => widget.anime['anime_id'];
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    pipChannel.setMethodCallHandler((call) async {
      if (call.method != 'modeChanged') return;
      final inPip = call.arguments == true;
      if (inPip == pictureInPicture) return;
      if (inPip) opening.elapsed.stop();
      setState(() => pictureInPicture = inPip);
    });
    unawaited(prepare());
    saveTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (video?.value.isPlaying == true) save();
    });
  }

  Future<void> applyBuffer(int seconds) async {
    if (seconds == preferences.bufferSeconds) {
      setState(() => bufferDraft = null);
      return;
    }
    setState(() {
      bufferDraft = seconds;
      savingBuffer = true;
    });
    try {
      await PlayerPreferences.update(widget.core, {'bufferSeconds': seconds});
    } catch (_) {
      if (mounted && !leaving) {
        setState(() {
          savingBuffer = false;
          bufferDraft = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Не удалось изменить размер буфера')),
        );
      }
      return;
    }
    if (!mounted || leaving) return;
    setState(() {
      preferences = preferences.copyWith(bufferSeconds: seconds);
      bufferDraft = null;
      savingBuffer = false;
    });
    if (video?.value.isInitialized == true) await switchTo(variant: quality);
  }

  Future<void> prepare() async {
    try {
      preferences = await PlayerPreferences.read(widget.core);
    } catch (_) {
      // Use the defaults if the saved settings cannot be read.
    }
    if (!mounted || leaving) return;
    if (widget.availableSources == null && hasAnilibria(widget.anime)) {
      sources.add(anilibriaSource([]));
    }
    if (sources.isEmpty) {
      appJournal.add(
        'Плеер · нет доступных источников',
        level: LogLevel.warning,
      );
      setState(() => error = 'Нет доступных источников');
      return;
    }
    final selection = widget.selection;
    source =
        selection?.source ?? defaultPlaybackSource(sources, saved?['player']);
    dub = selection?.dub ?? playbackIndex(dubbers, 'name', saved?['dubber']);
    episode = selection?.episode ?? 0;
    await load(resumeSaved: true);
  }

  Future<void> changePreferences(
    PlayerPreferences next, {
    bool closeChoices = false,
  }) async {
    final previous = preferences;
    if (previous.opening != next.opening) {
      opening.elapsed
        ..stop()
        ..reset();
    }
    setState(() {
      preferences = next;
      if (!next.autoNext) cancelNextEpisode();
      if (closeChoices) sheet = 'Настройки';
    });
    tick();
    try {
      await next.save(widget.core, previous);
    } catch (_) {
      if (mounted && !leaving) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Не удалось сохранить настройки плеера'),
          ),
        );
      }
    }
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
    cancelNextEpisode();
    completionHandled = false;
    opening.elapsed.stop();
    wasPlaying = false;
    resumePlayback = false;
    buffering = null;
    videoErrorLogged = false;
    final old = video;
    video = null;
    clearTapSeek();
    tapSeekQueue = Future.value();
    updatePlaybackWindow();
    old?.removeListener(tick);
    setState(() {
      error = null;
      sheet = null;
      controls = true;
      controlsHiddenAfterSeek = false;
      hud = false;
    });
    await old?.dispose();
    if (!alive()) return;
    Stopwatch? startup;
    try {
      if (episodes.isEmpty && sources[source]['name'] == anilibriaName) {
        final available = await loadAnilibriaEpisodes(widget.core, id);
        if (!alive()) return;
        dubbers[dub]['episodes'] = available;
      }
      if (episodes.isEmpty) throw StateError('Серии не найдены');
      if (matchEpisode != null)
        episode = playbackIndex(episodes, 'number', matchEpisode);
      if (!qualityOnly) position = sessionPositions[streamKey] ?? Duration.zero;
      if (resumeSaved &&
          saved?['player'] == sources[source]['name'] &&
          saved?['dubber'] == dubbers[dub]['name']) {
        if (widget.selection == null) {
          episode = playbackIndex(episodes, 'number', saved?['episode']);
        }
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
        final preferred = streams.indexWhere(
          (stream) => '${stream['quality']}' == preferences.quality,
        );
        quality = preferred < 0 ? 0 : preferred;
      }
      if (streams.isEmpty) throw StateError('Нет доступных потоков');
      await VideoBufferPreference.configure(preferences.bufferSeconds);
      if (!alive()) return;
      final uri = Uri.parse(streams[quality]['url']);
      final next = VideoPlayerController.networkUrl(
        uri,
        videoPlayerOptions: VideoPlayerOptions(allowBackgroundPlayback: true),
      );
      video = next;
      startup = Stopwatch()..start();
      appJournal.add('Видео · подключение к потоку · ${uri.host}');
      await next.initialize();
      appJournal.add('Видео · поток готов · ${startup.elapsedMilliseconds} мс');
      startup = null;
      if (!alive()) return;
      if (position > Duration.zero && position < next.value.duration)
        await next.seekTo(position);
      if (!alive()) return;
      await next.setPlaybackSpeed(preferences.speed);
      if (!alive()) return;
      next.addListener(tick);
      if (autoplay) {
        final lifecycle = WidgetsBinding.instance.lifecycleState;
        if (lifecycle == AppLifecycleState.hidden ||
            lifecycle == AppLifecycleState.paused) {
          resumePlayback = true;
        } else {
          await next.play();
        }
      }
      if (!alive()) return;
      await widget.core('change', {
        'collection': 'history',
        'id': id,
        'add': true,
      });
      libraryRevision.value++;
      if (alive()) showControls();
    } catch (e) {
      final timing = startup == null
          ? ''
          : ' · ${startup.elapsedMilliseconds} мс';
      appJournal.add(
        'Видео · ошибка открытия (${e.runtimeType})$timing',
        level: alive() ? LogLevel.error : LogLevel.info,
      );
      if (alive()) setState(() => error = 'Не удалось открыть серию\n$e');
    }
  }

  void updatePlaybackWindow() {
    final value = video?.value;
    final playing =
        !leaving &&
        value != null &&
        value.isInitialized &&
        value.isPlaying &&
        !value.hasError;
    if (playing != keepScreenOn) {
      keepScreenOn = playing;
      unawaited(screenChannel.invokeMethod<void>('setKeepScreenOn', playing));
    }

    final ratio = playing ? value.aspectRatio : null;
    if (ratio == pipAspectRatio) return;
    pipAspectRatio = ratio;
    unawaited(pipChannel.invokeMethod<void>('setAspectRatio', ratio));
  }

  void tick() {
    final v = video?.value;
    if (!mounted || leaving || v == null) return;
    if (tapSeekRequest == null && (!v.isBuffering || v.hasError)) {
      tapSeekPosition = null;
    }
    if (v.isBuffering) {
      buffering ??= Stopwatch()..start();
    } else if (buffering case final timer?) {
      buffering = null;
      appJournal.add('Видео · буферизация · ${timer.elapsedMilliseconds} мс');
    }
    if (v.hasError && !videoErrorLogged) {
      videoErrorLogged = true;
      appJournal.add('Видео · ошибка воспроизведения', level: LogLevel.error);
    }
    if (wasPlaying && !v.isPlaying && v.isInitialized) save();
    wasPlaying = v.isPlaying;
    updatePlaybackWindow();
    updateNextEpisode(v);
    hud =
        preferences.opening != OpeningSkipMode.disabled &&
        opening.update(
          v,
          foreground && !pictureInPicture,
          automatic: preferences.opening == OpeningSkipMode.automatic,
        );
    if (opening.dismissed) finishedOpenings.add(current['number']);
    if (hud && opening.expired) {
      finishOpening(skip: true);
      return;
    }
    setState(() {});
  }

  void updateNextEpisode(VideoPlayerValue value) {
    if (!value.isCompleted || value.hasError) {
      cancelNextEpisode();
      completionHandled = false;
      return;
    }
    if (completionHandled ||
        !preferences.autoNext ||
        episode + 1 >= episodes.length)
      return;

    completionHandled = true;
    nextEpisodeSeconds = 5;
    nextEpisodeTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (sheet != null ||
          lifecycle == AppLifecycleState.hidden ||
          lifecycle == AppLifecycleState.paused ||
          lifecycle == AppLifecycleState.detached)
        return;

      final remaining = nextEpisodeSeconds! - 1;
      if (remaining > 0) {
        setState(() => nextEpisodeSeconds = remaining);
      } else {
        cancelNextEpisode();
        unawaited(switchTo(ep: episode + 1));
      }
    });
  }

  void cancelNextEpisode() {
    nextEpisodeTimer?.cancel();
    nextEpisodeTimer = null;
    nextEpisodeSeconds = null;
  }

  void finishOpening({bool skip = false}) {
    final controller = video;
    if (controller == null || !hud || leaving || opening.dismissed) return;
    final end = skip ? opening.takeTarget() : null;
    if (!skip) opening.cancel();
    finishedOpenings.add(current['number']);
    setState(() => hud = false);
    if (end != null) unawaited(controller.seekTo(end));
  }

  void showControls() {
    if (controlsHiddenAfterSeek) return;
    hideTimer?.cancel();
    setState(() => controls = true);
    hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && sheet == null && video?.value.isPlaying == true)
        setState(() => controls = false);
    });
  }

  void clearTapSeek() {
    tapSeekRequest = null;
    tapSeekPosition = null;
  }

  void seekByTap(Duration position) {
    final controller = video;
    if (controller == null || leaving) return;
    final request = Object();
    hideTimer?.cancel();
    setState(() {
      tapSeekRequest = request;
      tapSeekPosition = position;
      controlsHiddenAfterSeek = true;
      controls = false;
    });

    // Keep only the latest target if more taps arrive during a platform seek.
    tapSeekQueue = tapSeekQueue.then((_) async {
      if (!mounted || leaving || tapSeekRequest != request) return;
      var keepPosition = false;
      try {
        await controller.seekTo(position);
        keepPosition =
            controller.value.isBuffering && !controller.value.hasError;
      } on PlatformException {
        // The timeline falls back to the controller's actual position.
      } finally {
        if (mounted && !leaving && tapSeekRequest == request) {
          setState(() {
            tapSeekRequest = null;
            if (!keepPosition) tapSeekPosition = null;
          });
        }
      }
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
    if (!foreground) opening.elapsed.stop();
    if (leaving) return;
    // On Android both the notification shade and a visible PiP window leave
    // Flutter inactive. Paused is sent when the activity is no longer visible.
    if (state == AppLifecycleState.paused && video?.value.isPlaying == true) {
      resumePlayback = true;
      unawaited(video!.pause());
    } else if (resumePlayback &&
        (state == AppLifecycleState.inactive || foreground)) {
      resumePlayback = false;
      unawaited(video!.play());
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
    cancelNextEpisode();
    updatePlaybackWindow();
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
    cancelNextEpisode();
    hideTimer?.cancel();
    saveTimer?.cancel();
    opening.cancel();
    WidgetsBinding.instance.removeObserver(this);
    pipChannel.setMethodCallHandler(null);
    leaving = true;
    updatePlaybackWindow();
    video?.removeListener(tick);
    video?.dispose();
    super.dispose();
  }

  Widget menu() {
    final chosenBuffer = bufferDraft ?? preferences.bufferSeconds;
    final playerOptions = sheet == openingSettings || sheet == seekSettings;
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
                title: sheet == 'Скорость' || sheet == 'Качество'
                    ? null
                    : Text(sheet!),
                leading: playerOptions
                    ? IconButton(
                        icon: const Icon(Icons.arrow_back),
                        tooltip: 'К настройкам плеера',
                        onPressed: () => setState(() => sheet = 'Настройки'),
                      )
                    : null,
                trailing: IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: exit,
                ),
              ),
              if (sheet == 'Настройки') ...[
                for (final name in ['Качество', 'Скорость'])
                  option(name, () => setState(() => sheet = name)),
                SwitchListTile(
                  title: const Text('Автопереход к следующей серии'),
                  value: preferences.autoNext,
                  onChanged: (value) =>
                      changePreferences(preferences.copyWith(autoNext: value)),
                ),
                ListTile(
                  title: const Text(openingSettings),
                  subtitle: Text(preferences.opening.label),
                  onTap: () => setState(() => sheet = openingSettings),
                ),
                ListTile(
                  title: const Text(seekSettings),
                  subtitle: Text('${preferences.seekSeconds} с'),
                  onTap: () => setState(() => sheet = seekSettings),
                ),
                VideoBufferSetting(
                  seconds: chosenBuffer,
                  onChanged: savingBuffer
                      ? null
                      : (value) => setState(() => bufferDraft = value),
                  onChangeEnd: applyBuffer,
                ),
              ],
              if (sheet == openingSettings)
                for (final mode in OpeningSkipMode.values)
                  option(
                    mode.label,
                    () => changePreferences(
                      preferences.copyWith(opening: mode),
                      closeChoices: true,
                    ),
                    selected: mode == preferences.opening,
                  ),
              if (sheet == seekSettings)
                for (final seconds in PlayerPreferences.seekSteps)
                  option(
                    '$seconds с',
                    () => changePreferences(
                      preferences.copyWith(seekSeconds: seconds),
                      closeChoices: true,
                    ),
                    selected: seconds == preferences.seekSeconds,
                  ),
              if (sheet == 'Скорость')
                for (final rate in PlayerPreferences.speeds)
                  option('$rate×', () {
                    unawaited(
                      changePreferences(preferences.copyWith(speed: rate)),
                    );
                    video?.setPlaybackSpeed(rate);
                    setState(() => sheet = null);
                    showControls();
                  }, selected: rate == preferences.speed),
              if (sheet == 'Качество')
                for (var i = 0; i < streams.length; i++)
                  option('${streams[i]['quality']}', () {
                    unawaited(
                      changePreferences(
                        preferences.copyWith(
                          quality: '${streams[i]['quality']}',
                        ),
                      ),
                    );
                    if (i == quality) {
                      unawaited(exit());
                    } else {
                      unawaited(switchTo(variant: i));
                    }
                  }, selected: i == quality),
            ],
          ),
        ),
      ),
    );
  }

  Widget episodeSelection() {
    final title = sheet!;
    final (labels, selected, select) = switch (title) {
      voiceMenu => (
        [for (final voice in dubbers) voice['name'] as String],
        dub,
        (int index) => switchTo(voice: index),
      ),
      sourceMenu => (
        [for (final player in sources) player['name'] as String],
        source,
        (int index) => switchTo(player: index),
      ),
      _ => (
        [for (final item in episodes) 'Серия ${item['number']}'],
        episode,
        (int index) => switchTo(ep: index),
      ),
    };
    return EpisodeSelectionPanel(
      key: ValueKey(title),
      header: ListTile(
        title: Text(title),
        leading: title != episodeMenu
            ? IconButton(
                tooltip: 'К списку серий',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => setState(() => sheet = episodeMenu),
              )
            : null,
        trailing: IconButton(
          tooltip: 'Закрыть выбор серии',
          icon: const Icon(Icons.close),
          onPressed: exit,
        ),
      ),
      shortcuts: [
        if (title == episodeMenu)
          for (final name in [sourceMenu, voiceMenu])
            ListTile(
              title: Text(name),
              onTap: () => setState(() => sheet = name),
            ),
      ],
      labels: labels,
      selected: selected,
      onSelect: (index) {
        if (index == selected && video?.value.isInitialized == true) {
          unawaited(exit());
        } else {
          unawaited(select(index));
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = video?.value;
    final ready = v?.isInitialized == true;
    final loading = !ready || v?.isBuffering == true;
    final countdown = nextEpisodeSeconds;
    final episodesAvailable = episodes.isNotEmpty;
    final showHeaderControls = controls || !ready;
    return PopScope(
      canPop: leaving,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) exit();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: OrientationBuilder(
          builder: (_, orientation) {
            if (!pictureInPicture && orientation == Orientation.portrait)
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
                if (!pictureInPicture) ...[
                  IgnorePointer(
                    child: AnimatedOpacity(
                      opacity: controls ? 1 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0xb3000000),
                              Colors.transparent,
                              Colors.transparent,
                              Color(0xd9000000),
                            ],
                            stops: [0, 0.22, 0.70, 1],
                          ),
                        ),
                      ),
                    ),
                  ),
                  PlayerSeekGestures(
                    controller: video,
                    pendingPosition: tapSeekPosition,
                    stepSeconds: preferences.seekSeconds,
                    onSeek: seekByTap,
                    onSingleTap: () {
                      if (sheet != null || leaving) return;
                      controlsHiddenAfterSeek = false;
                      if (controls) {
                        setState(() => controls = false);
                      } else {
                        showControls();
                      }
                    },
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
                              onPressed: () =>
                                  setState(() => sheet = sourceMenu),
                              child: const Text('Выбрать источник'),
                            ),
                        ],
                      ),
                    ),
                  if (showHeaderControls)
                    Align(
                      alignment: Alignment.topCenter,
                      child: SafeArea(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: kMinInteractiveDimension,
                          ),
                          child: Row(
                            children: [
                              IconButton(
                                onPressed: exit,
                                icon: const Icon(Icons.arrow_back),
                              ),
                              Expanded(
                                child: Text(
                                  widget.anime['title'],
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (controls && episodesAvailable)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: FilledButton(
                                    onPressed: () =>
                                        setState(() => sheet = episodeMenu),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: playerControlBackground,
                                      foregroundColor: Colors.white,
                                      side: BorderSide.none,
                                    ),
                                    child: Text('Серия ${current['number']}'),
                                  ),
                                ),
                              if (ready && controls)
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
                    ),
                  if (error == null &&
                      v?.hasError != true &&
                      !controlsHiddenAfterSeek &&
                      (controls || loading))
                    EpisodeControls(
                      isPlaying: v?.isPlaying == true,
                      isLoading: loading,
                      showEpisodeNavigation: ready && controls,
                      onPrevious: episode > 0
                          ? () => switchTo(ep: episode - 1)
                          : null,
                      onPlayPause: () {
                        v?.isPlaying == true ? video?.pause() : video?.play();
                        showControls();
                      },
                      onNext: episodesAvailable && episode + 1 < episodes.length
                          ? () => switchTo(ep: episode + 1)
                          : null,
                    ),
                  if (ready && controls)
                    PlayerTimeline(
                      video!,
                      pendingPosition: tapSeekPosition,
                      onScrub: tapSeekPosition == null
                          ? null
                          : () => setState(clearTapSeek),
                    ),
                  if (!controlsHiddenAfterSeek)
                    Positioned(
                      left: 20,
                      right: 20 + MediaQuery.paddingOf(context).right,
                      bottom: 64 + MediaQuery.paddingOf(context).bottom,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: countdown != null && sheet == null
                            ? Material(
                                color: const Color(0xff141414),
                                shape: const StadiumBorder(),
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    left: 16,
                                    right: 4,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          'Следующая серия через $countdown с',
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            setState(cancelNextEpisode),
                                        child: const Text('Отмена'),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : OpeningPrompt(
                                clock: opening,
                                visible:
                                    ready && hud && !leaving && sheet == null,
                                onSkip: () => finishOpening(skip: true),
                                onDismiss: finishOpening,
                              ),
                      ),
                    ),
                  if (sheet != null) ...[
                    GestureDetector(
                      onTap: exit,
                      child: const ColoredBox(color: Colors.black54),
                    ),
                    if (sheet == episodeMenu ||
                        sheet == sourceMenu ||
                        sheet == voiceMenu)
                      episodeSelection()
                    else
                      menu(),
                  ],
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}
