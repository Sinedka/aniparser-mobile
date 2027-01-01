import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../core/core_api.dart';
import '../../core/failure_message.dart';
import '../../shared/widgets/diagnostic_report.dart';
import '../../shared/widgets/effects.dart';
import '../downloads/download_queue.dart';
import '../../diagnostics/journal.dart';
import '../library/collections.dart';
import '../account/presence.dart';
import '../../shared/anime_record.dart';
import 'episode_controls.dart';
import 'episode_selection_panel.dart';
import 'opening_clock.dart';
import 'opening_prompt.dart';
import 'playback_sources.dart';
import 'playback_tools.dart';
import 'player_panel.dart';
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
    this.downloads,
  });
  final CoreCall core;
  final RecordData anime;
  final List<RecordData>? availableSources;
  final PlaybackSelection? selection;
  final DownloadQueue? downloads;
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

  final sources = <RecordData>[];
  bool prepared = false;
  int downloadCount = -1;
  int source = 0, dub = 0, episode = 0, quality = 0, version = 0;
  PlayerPreferences preferences = const PlayerPreferences();
  Timer? nextEpisodeTimer;
  int? nextEpisodeSeconds;
  bool completionHandled = false;
  final watched = <(String, String, String)>{};
  int? failureStatus;
  int? bufferDraft;
  bool savingBuffer = false;
  static _PlayerState? _windowOwner;
  bool _onTop = false;
  bool get foreground =>
      _onTop &&
      (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) ==
          AppLifecycleState.resumed;
  bool controls = true, leaving = false;
  bool pictureInPicture = false, resumePlayback = false;
  bool keepScreenOn = false;
  double? pipAspectRatio;
  List<RecordData> streams = [];
  VideoPlayerController? video;
  Duration? tapSeekPosition;
  Duration? loadingPosition;
  Object? tapSeekRequest;
  Future<void> tapSeekQueue = Future.value();
  final sessionPositions = <(String, String, String), Duration>{};
  (String, String, String) get streamKey {
    final (player, voice) = playbackOrigin(sources[source], dubbers[dub]);
    return (player, voice, current['number'] as String);
  }

  double zoom = 1, initialZoom = 1;
  bool remaining = false, scrubbing = false, resumeAfterScrub = false;
  Timer? retryTimer, stableTimer;
  int retries = 0;
  bool retryAutoplay = true;
  final warmed = <String>{};
  String? nextIframe;
  List<RecordData>? nextStreams;
  bool wasPlaying = false;
  Stopwatch? buffering;
  final finishedOpenings = <String>{};
  OpeningClock opening = OpeningClock.from(null);
  bool hud = false;
  String? error, sheet;
  Timer? hideTimer, saveTimer, bufferTimer;
  bool saveWarningShown = false;
  Future<void> pendingSave = Future.value();
  late RecordData? saved = widget.anime['save_data'] as RecordData?;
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
    widget.downloads?.addListener(_downloadsChanged);
    unawaited(prepare());
    saveTimer = trackPlayback(
      () => video?.value.isPlaying == true,
      () => save(flush: false),
    );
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
    if (video?.value.isInitialized == true && error == null) {
      await switchTo(variant: quality);
    }
  }

  Future<void> prepare() async {
    try {
      await _prepare();
    } catch (failure) {
      if (!mounted || leaving) return;
      setState(() {
        sources.clear();
        source = dub = episode = 0;
        error = failureMessage(
          failure,
          'Не удалось получить список серий. Обновите карточку аниме.',
        );
      });
    }
  }

  Future<void> _prepare() async {
    downloadCount = -1;
    sources
      ..clear()
      ..addAll(widget.availableSources ?? playbackSources(widget.anime));
    final before = preferences.values;
    try {
      final stored = await PlayerPreferences.read(widget.core)
          .timeout(const Duration(seconds: 5));
      if (!mounted || leaving) return;
      final edits = preferences.values.entries.where(
        (e) => before[e.key] != e.value,
      );
      setState(
        () => preferences = PlayerPreferences.fromValues({
          ...stored.values,
          ...Map.fromEntries(edits),
        }),
      );
    } catch (_) {
      // Use the defaults if the saved settings cannot be read.
    }
    await widget.downloads?.ready.timeout(
      const Duration(seconds: 5),
      onTimeout: () {},
    );
    if (!mounted || leaving) return;
    String? player, voice, number;
    final selection = widget.selection;
    if (selection != null) {
      final selectedSource = sources[selection.source];
      final selectedDub = rows(selectedSource['dubbers'])[selection.dub];
      (player, voice) = playbackOrigin(selectedSource, selectedDub);
      number =
          rows(selectedDub['episodes'])[selection.episode]['number'] as String;
    }
    _updateDownloadedSource();
    if (!widget.anime.containsKey('save_data') &&
        sources.any((source) => source['name'] == downloadPlayer)) {
      try {
        saved =
            await widget
                    .core('savedProgress', {'id': id})
                    .timeout(const Duration(seconds: 2))
                as RecordData?;
      } catch (_) {
        // A saved file can start playing if the IPC service is unavailable.
      }
      if (!mounted || leaving) return;
      _updateDownloadedSource();
    }
    if (sources.isEmpty) {
      appJournal.add(
        'Плеер · нет доступных источников',
        level: LogLevel.warning,
      );
      setState(
        () =>
            error = 'Нет доступных источников. Откройте карточку аниме заново.',
      );
      return;
    }
    _select(
      initialPlayback(
        sources,
        saved,
        selection,
        player: player,
        voice: voice,
        number: number,
      ),
    );
    prepared = true;
    await load(resumeSaved: true, keepSettings: true);
  }

  void _select(PlaybackSelection selection) {
    source = selection.source;
    dub = selection.dub;
    episode = selection.episode;
  }

  bool _updateDownloadedSource() {
    final queue = widget.downloads;
    if (queue == null) return false;
    final files = queue.forAnime(id).toList();
    if (files.length == downloadCount) return false;
    downloadCount = files.length;
    final local = downloadedSource(files);
    if (local == null) return false;
    final index = sources.indexWhere(
      (source) => source['name'] == downloadPlayer,
    );
    if (index < 0) {
      sources.add(local);
    } else {
      sources[index] = local;
    }
    return true;
  }

  void _downloadsChanged() {
    if (!mounted || leaving || !prepared || episodes.isEmpty) return;
    final (player, voice, number) = streamKey;
    final wasLocal = sources[source]['name'] == downloadPlayer;
    final hadLocal =
        downloadedSelection(
          sources,
          player: player,
          dubber: voice,
          episode: number,
        ) !=
        null;
    if (!_updateDownloadedSource()) return;
    final local = downloadedSelection(
      sources,
      player: player,
      dubber: voice,
      episode: number,
    );
    if (local != null && wasLocal) {
      setState(() => _select(local));
    } else if (local != null && !hadLocal) {
      final previous = video?.value;
      final position = previous?.position ?? sessionPositions[streamKey];
      final autoplay =
          previous?.isInitialized != true ||
          previous!.isPlaying ||
          resumePlayback;
      unawaited(save());
      setState(() => _select(local));
      unawaited(load(position: position, autoplay: autoplay));
    } else {
      setState(() {});
    }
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
      if (!next.autoNext) {
        cancelNextEpisode();
        if (warmed.remove('next') && video != null) {
          unawaited(playbackTool<void>('cancel', video!.dataSource));
          nextIframe = null;
          nextStreams = null;
        }
      }
      if (closeChoices) sheet = 'Настройки';
    });
    tick();
    try {
      await next.save(widget.core, previous);
      if (mounted &&
          !leaving &&
          preferences.speed == next.speed &&
          previous.speed != next.speed) {
        await _control((controller) => controller.setPlaybackSpeed(next.speed));
      }
    } catch (_) {
      if (mounted && !leaving && preferences == next) {
        setState(() => preferences = previous);
        if (previous.speed != next.speed) {
          await _control(
            (controller) => controller.setPlaybackSpeed(previous.speed),
          );
          if (!mounted || leaving) return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Не удалось сохранить настройки плеера'),
          ),
        );
      }
    }
  }

  Future<void> save({bool flush = true}) {
    final value = video?.value;
    if (value == null ||
        !value.isInitialized ||
        value.hasError ||
        episodes.isEmpty ||
        error != null)
      return pendingSave;
    final key = streamKey;
    sessionPositions[key] = value.position;
    final data = {
      'id': id,
      'player': key.$1,
      'dubber': key.$2,
      'episode': key.$3,
      'time': value.position.inSeconds,
      if (flush) 'flush': true,
    };
    pendingSave = pendingSave.then((_) async {
      try {
        await widget.core('progress', data).timeout(const Duration(seconds: 5));
        saveWarningShown = false;
      } catch (_) {
        if (mounted && !leaving && !saveWarningShown) {
          saveWarningShown = true;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Не удалось сохранить позицию просмотра. Повторим автоматически.',
              ),
            ),
          );
        }
      }
    });
    return pendingSave;
  }

  Future<void> load({
    bool reconnecting = false,
    bool keepSettings = false,
    bool resumeSaved = false,
    Duration? position,
    bool qualityOnly = false,
    bool autoplay = true,
    String? matchEpisode,
  }) async {
    retryTimer?.cancel();
    stableTimer?.cancel();
    retryTimer = null;
    stableTimer = null;
    if (!reconnecting) retries = 0;
    retryAutoplay = autoplay;
    loadingPosition = position;
    scrubbing = false;
    warmed.clear();
    final generation = ++version;
    bool alive() => mounted && generation == version && !leaving;
    cancelNextEpisode();
    completionHandled = false;
    opening.elapsed.stop();
    wasPlaying = false;
    resumePlayback = false;
    bufferTimer?.cancel();
    bufferTimer = null;
    buffering = null;
    final old = video;
    video = null;
    clearTapSeek();
    tapSeekQueue = Future.value();
    updatePlaybackWindow();
    old?.removeListener(tick);
    setState(() {
      error = null;
      failureStatus = null;
      if (!keepSettings) sheet = null;
      if (!qualityOnly) streams = [];
      controls = true;
      hud = false;
    });
    if (old != null) await _release(old);
    if (!alive()) return;
    Stopwatch? startup;
    try {
      if (sources.isEmpty) throw StateError('Нет доступных источников');
      if (episodes.isEmpty) throw StateError('Серии не найдены');
      if (matchEpisode != null)
        episode = playbackIndex(episodes, 'number', matchEpisode);
      position ??= sessionPositions[streamKey] ?? Duration.zero;
      final resumed = resumePlaybackPosition(
        episodes,
        episode,
        position,
        streamKey,
        saved,
        resumeSaved: resumeSaved,
        explicitSelection: widget.selection != null,
      );
      episode = resumed.episode;
      position = resumed.position;
      loadingPosition = position;
      // Preserve the intended seek across resolution/initialization failures
      // before the controller has produced its first position event.
      if (position > Duration.zero) sessionPositions[streamKey] = position;
      if (!qualityOnly) {
        quality = 0;
        opening.cancel();
        opening = OpeningClock.from(current['skips']?['opening']);
        if (finishedOpenings.contains(current['number'])) opening.cancel();
        final cached =
            !reconnecting &&
                nextIframe != null &&
                nextIframe == current['iframe_url']
            ? nextStreams
            : null;
        nextIframe = null;
        nextStreams = null;
        final options = cached ?? await resolveStreams(current);
        if (!alive()) return;
        streams = options;
        setState(
          () => quality = preferredQuality(streams, preferences.quality),
        );
      }
      if (streams.isEmpty) throw StateError('Нет доступных потоков');
      try {
        await VideoBufferPreference.configure(preferences.bufferSeconds)
            .timeout(const Duration(seconds: 5));
      } on PlatformException {
        // Playback can continue with the platform buffer defaults.
      } on TimeoutException {
        // A delayed preference must not block opening a video.
      }
      if (!alive()) return;
      final options = VideoPlayerOptions(allowBackgroundPlayback: true);
      final stream = streams[quality];
      final path = stream['path'] as String?;
      if (path == null) {
        final url = Uri.tryParse(stream['url'] as String? ?? '');
        if (url == null ||
            !url.hasAuthority ||
            !['https', 'http'].contains(url.scheme)) {
          throw StateError('Invalid stream URL');
        }
      }
      final next = path == null
          ? VideoPlayerController.networkUrl(
              Uri.parse(stream['url']),
              videoPlayerOptions: options,
            )
          : VideoPlayerController.file(File(path), videoPlayerOptions: options);
      video = next;
      startup = Stopwatch()..start();
      appJournal.add(
        'Видео · подключение к потоку · ${path == null ? Uri.parse(stream['url']).host : 'локальный файл'}',
      );
      await next.initialize().timeout(const Duration(seconds: 30));
      appJournal.add('Видео · поток готов · ${startup.elapsedMilliseconds} мс');
      startup = null;
      if (!alive()) return;
      if (position > Duration.zero && position < next.value.duration)
        await next.seekTo(position).timeout(const Duration(seconds: 10));
      if (!alive()) return;
      await next
          .setPlaybackSpeed(preferences.speed)
          .timeout(const Duration(seconds: 10));
      if (!alive()) return;
      loadingPosition = null;
      next.addListener(tick);
      if (autoplay) {
        final lifecycle = WidgetsBinding.instance.lifecycleState;
        if (!_onTop ||
            lifecycle == AppLifecycleState.hidden ||
            lifecycle == AppLifecycleState.paused) {
          resumePlayback = true;
        } else {
          await next.play().timeout(const Duration(seconds: 10));
        }
      }
      if (!alive() || error != null) return;
      showControls();
      unawaited(_recordHistory());
    } catch (failure) {
      if (!alive()) return;
      final timing = startup == null
          ? ''
          : ' · ${startup.elapsedMilliseconds} мс';
      appJournal.add(
        'Видео · ошибка открытия (${failure.runtimeType})$timing',
        level: alive() ? LogLevel.error : LogLevel.info,
      );
      final broken = video;
      video = null;
      broken?.removeListener(tick);
      _playbackFailed(failure);
      if (broken != null) unawaited(_release(broken));
    }
  }

  Future<List<RecordData>> resolveStreams(RecordData item) async {
    final options =
        item['qualities'] ??
        await widget
            .core('streams', {'iframe': item['iframe_url']})
            .timeout(const Duration(seconds: 30));
    return rows(options)
        .where(
          (stream) =>
              stream['path'] is String ||
              (stream['url'] is String && (stream['url'] as String).isNotEmpty),
        )
        .toList();
  }

  void warmPlayback(VideoPlayerValue v) {
    if (!foreground ||
        !v.isPlaying ||
        v.isBuffering ||
        v.isCompleted ||
        scrubbing ||
        v.duration <= Duration.zero ||
        video!.dataSource.startsWith('file:') ||
        v.position < const Duration(seconds: 2))
      return;
    warmed.remove('suspended');
    final uri = video!.dataSource;
    final chapters = chaptersOf(current['skips'], v.duration);
    for (final c in chapters) {
      if (c.start - v.position <= const Duration(seconds: 25) &&
          v.position < c.end &&
          c.end < v.duration - const Duration(seconds: 2) &&
          warmed.add(c.label)) {
        unawaited(
          playbackTool<void>('preload', uri, {
            'url': uri,
            'ms': c.end.inMilliseconds,
          }),
        );
        return;
      }
    }
    if (!preferences.autoNext || warmed.contains('next')) return;
    final ending = chapters.where((c) => c.label == 'Эндинг').firstOrNull;
    final nearEnd =
        v.duration - v.position <= const Duration(seconds: 60) ||
        (ending != null &&
            v.position >= ending.start - const Duration(seconds: 15));
    if (!nearEnd) return;
    warmed.add('next');
    final target = adjacent(1);
    if (target == null || sources[target.source]['name'] == downloadPlayer)
      return;
    final voice = rows(sources[target.source]['dubbers'])[target.dub];
    final item = rows(voice['episodes'])[target.episode];
    unawaited(warmNext(version, uri, item));
  }

  Future<void> warmNext(int generation, String uri, RecordData item) async {
    try {
      final options = await resolveStreams(item);
      if (!mounted ||
          leaving ||
          generation != version ||
          video?.value.isBuffering == true ||
          !preferences.autoNext ||
          !foreground ||
          error != null ||
          options.isEmpty)
        return;
      final stream = options[preferredQuality(options, preferences.quality)];
      final url = stream['url'];
      if (url is! String) return;
      nextIframe = item['iframe_url'] as String?;
      nextStreams = options;
      await playbackTool<void>('preload', uri, {'url': url, 'ms': 0});
    } catch (_) {
      // A speculative request must never interrupt the current episode.
    }
  }

  void retryPlayback() {
    if (!mounted || leaving || error == null || episodes.isEmpty) return;
    if (!foreground || sheet != null) {
      retryTimer = Timer(const Duration(seconds: 2), retryPlayback);
      return;
    }
    unawaited(
      load(
        reconnecting: true,
        autoplay: retryAutoplay,
        position: sessionPositions[streamKey],
      ),
    );
  }

  Future<void> _recordHistory() async {
    try {
      await widget
          .core('change', {'collection': 'history', 'id': id, 'add': true})
          .then<void>((_) => libraryRevision.value++);
    } catch (_) {
      // History is best-effort, including when opening a local episode offline.
    }
  }

  void _playbackFailed(Object? cause) {
    if (!mounted || leaving || error != null) return;
    final controller = video;
    // Startup failures are logged in load(). Runtime errors can be repeated
    // by the platform and are deduplicated by the error guard above.
    if (controller != null) {
      appJournal.add('Видео · ошибка воспроизведения', level: LogLevel.error);
    }
    stableTimer?.cancel();
    stableTimer = null;
    scrubbing = false;
    final online =
        episodes.isNotEmpty && sources[source]['name'] != downloadPlayer;
    if (online && retries < 3 && recoverablePlaybackError(cause)) {
      retryTimer = Timer(Duration(seconds: 2 << retries), retryPlayback);
      retries++;
    }
    if (controller != null &&
        !controller.value.hasError &&
        controller.value.isPlaying) {
      unawaited(_pauseAfterFailure(controller));
    }
    cancelNextEpisode();
    bufferTimer?.cancel();
    hideTimer?.cancel();
    opening.cancel();
    setState(() {
      controls = true;
      hud = false;
      failureStatus = cause is CoreFailure ? cause.status : null;
      error = failureMessage(
        cause,
        'Не удалось воспроизвести серию. Повторите попытку или выберите другой источник.',
      );
    });
    updatePlaybackWindow();
  }

  Future<void> _copyPlaybackReport() async {
    final hasEpisode = episodes.isNotEmpty && episode < episodes.length;
    final origin = hasEpisode ? streamKey : ('—', '—', '—');
    final stream = quality < streams.length ? streams[quality] : null;
    final queue = widget.downloads;
    await copyReport(
      context,
      diagnosticReport(
        operation: 'Воспроизведение',
        anime: widget.anime,
        player: origin.$1,
        dubber: origin.$2,
        episode: origin.$3,
        quality: stream?['quality']?.toString() ?? preferences.quality,
        local: stream?['path'] != null,
        appVersion: queue?.appVersion,
        sdk: queue?.sdk,
        position: sessionPositions[origin],
        reason: error ?? 'Ошибка воспроизведения',
        status: failureStatus,
      ),
    );
  }

  Future<void> _pauseAfterFailure(VideoPlayerController controller) async {
    try {
      await controller.pause().timeout(const Duration(seconds: 2));
    } catch (_) {
      // Retry replaces the failed controller.
    }
  }

  Future<void> _release(VideoPlayerController controller) async {
    try {
      await controller.dispose().timeout(const Duration(seconds: 3));
    } catch (failure) {
      debugPrint('Video cleanup failed: ${failure.runtimeType}');
    }
  }

  Future<void> _control(
    Future<void> Function(VideoPlayerController) action,
  ) async {
    final controller = video;
    if (controller == null || leaving || error != null) return;
    try {
      await action(controller).timeout(const Duration(seconds: 10));
    } catch (failure) {
      if (controller == video) _playbackFailed(failure);
    }
  }

  Future<void> _windowHint(Future<void> operation) async {
    try {
      await operation;
    } on PlatformException {
      // PiP and screen-on hints are optional on some Android devices.
    }
  }

  PresenceReporter? presence;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    presence = Presence.of(context);
    final current = ModalRoute.isCurrentOf(context) ?? true;
    if (_onTop == current) return;
    _onTop = current;
    if (current) {
      _windowOwner = this;
      pipChannel.setMethodCallHandler((call) async {
        if (call.method != 'modeChanged') return;
        final inPip = call.arguments == true;
        if (!mounted || !_onTop || leaving || inPip == pictureInPicture) return;
        if (inPip) opening.elapsed.stop();
        setState(() => pictureInPicture = inPip);
      });
    } else {
      pictureInPicture = false;
      _releaseWindow();
    }
    // pause/play trigger the controller's listeners. Wait until the navigator
    // has finished rebuilding and ignore superseded route transitions.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || leaving || _onTop != current) return;
      didChangeAppLifecycleState(
        WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed,
      );
      updatePlaybackWindow();
    });
  }

  void _releaseWindow() {
    if (_windowOwner == this) {
      updatePlaybackWindow();
      pipChannel.setMethodCallHandler(null);
      _windowOwner = null;
    }
    keepScreenOn = false;
    pipAspectRatio = null;
  }

  void updatePlaybackWindow() {
    if (_windowOwner != this) return;
    final value = video?.value;
    final playing =
        _onTop &&
        !leaving &&
        error == null &&
        value != null &&
        value.isInitialized &&
        value.isPlaying &&
        !value.hasError;
    if (playing != keepScreenOn) {
      keepScreenOn = playing;
      presence?.watching(
        playing ? (id: id, title: titleOf(widget.anime)) : null,
      );
      unawaited(
        _windowHint(
          screenChannel.invokeMethod<void>('setKeepScreenOn', playing),
        ),
      );
    }

    final ratio = playing ? value.aspectRatio : null;
    if (ratio == pipAspectRatio) return;
    pipAspectRatio = ratio;
    unawaited(
      _windowHint(pipChannel.invokeMethod<void>('setAspectRatio', ratio)),
    );
  }

  void tick() {
    final v = video?.value;
    if (!mounted || leaving || v == null) return;
    if (v.hasError) {
      _playbackFailed(v.errorDescription);
      return;
    }
    if (error != null) return;
    if (v.isBuffering && warmed.isNotEmpty && !warmed.contains('suspended')) {
      unawaited(playbackTool<void>('cancel', video!.dataSource));
      warmed.add('suspended');
    }
    if (v.isPlaying && !v.isBuffering) {
      retryAutoplay = true;
      if (retries > 0)
        stableTimer ??= Timer(const Duration(seconds: 15), () {
          retries = 0;
          stableTimer = null;
        });
      warmPlayback(v);
    } else {
      stableTimer?.cancel();
      stableTimer = null;
    }
    if (v.isBuffering && foreground && (v.isPlaying || retryAutoplay)) {
      bufferTimer ??= Timer(const Duration(seconds: 45), () {
        bufferTimer = null;
        final controller = video;
        if (!mounted ||
            leaving ||
            !foreground ||
            controller == null ||
            !controller.value.isBuffering)
          return;
        _playbackFailed(TimeoutException('Buffering'));
      });
    } else {
      bufferTimer?.cancel();
      bufferTimer = null;
    }
    if (v.isInitialized &&
        v.position > Duration.zero &&
        !v.isCompleted &&
        episodes.isNotEmpty) {
      sessionPositions[streamKey] = v.position;
    }
    if (tapSeekRequest == null && !v.isBuffering) {
      tapSeekPosition = null;
    }
    if (v.isBuffering) {
      buffering ??= Stopwatch()..start();
    } else if (buffering case final timer?) {
      buffering = null;
      appJournal.add('Видео · буферизация · ${timer.elapsedMilliseconds} мс');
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
    if (episodes.isNotEmpty && watched.add(streamKey)) {
      final key = streamKey;
      final queue = widget.downloads;
      if (queue != null)
        unawaited(queue.markWatched(id, key.$1, key.$2, key.$3));
    }
    final delay = autoNextDelay(
      enabled: preferences.autoNext,
      available: adjacent(1) != null,
      handled: completionHandled,
    );
    if (delay == 0) return;
    completionHandled = true;
    nextEpisodeSeconds = delay;
    nextEpisodeTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (!_onTop ||
          sheet != null ||
          lifecycle == AppLifecycleState.hidden ||
          lifecycle == AppLifecycleState.paused ||
          lifecycle == AppLifecycleState.detached)
        return;

      final remaining = nextEpisodeSeconds! - 1;
      if (remaining > 0) {
        setState(() => nextEpisodeSeconds = remaining);
      } else {
        cancelNextEpisode();
        unawaited(moveEpisode(1));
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
    if (end != null) unawaited(_control((v) => v.seekTo(end)));
  }

  void showControls() {
    hideTimer?.cancel();
    setState(() => controls = true);
    hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted &&
          !scrubbing &&
          error == null &&
          sheet == null &&
          video?.value.isPlaying == true)
        setState(() => controls = false);
    });
  }

  void clearTapSeek() {
    tapSeekRequest = null;
    tapSeekPosition = null;
  }

  void startScrub() {
    hideTimer?.cancel();
    resumeAfterScrub = video?.value.isPlaying == true;
    setState(() {
      scrubbing = true;
      clearTapSeek();
    });
    if (resumeAfterScrub) unawaited(_control((v) => v.pause()));
  }

  void endScrub() {
    if (!scrubbing || leaving) return;
    scrubbing = false;
    final controller = video;
    if (resumeAfterScrub) {
      unawaited(
        tapSeekQueue.then((_) {
          if (mounted &&
              controller == video &&
              !leaving &&
              !scrubbing &&
              foreground &&
              controller != null &&
              controller.value.position < controller.value.duration) {
            unawaited(_control((v) => v.play()));
            showControls();
          }
        }),
      );
    }
    showControls();
  }

  void seekByTap(Duration position) {
    final controller = video;
    if (controller == null || leaving || error != null) return;
    final request = Object();
    hideTimer?.cancel();
    setState(() {
      tapSeekRequest = request;
      tapSeekPosition = position;
      if (!scrubbing) controls = false;
    });

    // Keep only the latest target if more taps arrive during a platform seek.
    tapSeekQueue = tapSeekQueue.then((_) async {
      if (!mounted || leaving || tapSeekRequest != request) return;
      var keepPosition = false;
      try {
        await controller.seekTo(position).timeout(const Duration(seconds: 10));
        keepPosition =
            controller.value.isBuffering && !controller.value.hasError;
      } catch (failure) {
        if (mounted &&
            !leaving &&
            controller == video &&
            tapSeekRequest == request) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                failureMessage(
                  failure,
                  'Не удалось перемотать видео. Попробуйте ещё раз.',
                ),
              ),
            ),
          );
        }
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

  PlaybackSelection? adjacent(int step) {
    if (episodes.isEmpty) return null;
    return adjacentEpisode(sources, (
      source: source,
      dub: dub,
      episode: episode,
    ), step);
  }

  Future<void> moveEpisode(int step) async {
    final target = adjacent(step);
    if (target == null) return;
    unawaited(save());
    _select(target);
    await load();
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
    final autoplay =
        error != null ||
        variant == null ||
        video?.value.isPlaying == true ||
        ((video?.value.isBuffering == true || loadingPosition != null) &&
            retryAutoplay);
    final position = error != null && episodes.isNotEmpty
        ? sessionPositions[streamKey] ?? Duration.zero
        : loadingPosition ?? video?.value.position ?? Duration.zero;
    unawaited(save());
    if (player != null) {
      source = player;
      dub = 0;
      episode = 0;
    }
    if (voice != null) {
      dub = voice;
      episode = 0;
    }
    if (ep != null) {
      episode = ep;
      if (sources[source]['name'] != downloadPlayer) {
        final (player, voice, number) = streamKey;
        final local = downloadedSelection(
          sources,
          player: player,
          dubber: voice,
          episode: number,
        );
        if (local != null) _select(local);
      }
    }
    if (variant != null) quality = variant;
    await load(
      qualityOnly: variant != null,
      matchEpisode: player != null || voice != null ? previousNumber : null,
      autoplay: autoplay,
      position: variant != null ? position : null,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!foreground) {
      if (video != null && warmed.isNotEmpty)
        unawaited(playbackTool<void>('cancel', video!.dataSource));
      opening.elapsed.stop();
      bufferTimer?.cancel();
      bufferTimer = null;
    }
    if (leaving) return;
    // On Android both the notification shade and a visible PiP window leave
    // Flutter inactive. Paused is sent when the activity is no longer visible.
    if ((!_onTop || state == AppLifecycleState.paused) &&
        video?.value.isPlaying == true) {
      resumePlayback = true;
      unawaited(_control((v) => v.pause()));
    } else if (_onTop &&
        resumePlayback &&
        (state == AppLifecycleState.inactive || foreground)) {
      resumePlayback = false;
      unawaited(_control((v) => v.play()));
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
    bufferTimer?.cancel();
    retryTimer?.cancel();
    stableTimer?.cancel();
    saveTimer?.cancel();
    try {
      await video?.pause().timeout(const Duration(seconds: 2));
    } catch (_) {
      // The route must still close if the decoder has already stopped.
    }
    await save().timeout(const Duration(seconds: 2), onTimeout: () {});
    if (mounted) {
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
    }
  }

  @override
  void dispose() {
    widget.downloads?.removeListener(_downloadsChanged);
    version++;
    cancelNextEpisode();
    hideTimer?.cancel();
    bufferTimer?.cancel();
    retryTimer?.cancel();
    stableTimer?.cancel();
    saveTimer?.cancel();
    opening.cancel();
    WidgetsBinding.instance.removeObserver(this);
    leaving = true;
    _releaseWindow();
    video?.removeListener(tick);
    if (video case final controller?) unawaited(_release(controller));
    super.dispose();
  }

  Widget menu() {
    final chosenBuffer = bufferDraft ?? preferences.bufferSeconds;
    final playerOptions =
        sheet == openingSettings ||
        sheet == seekSettings ||
        sheet == 'Статистика' ||
        sheet == 'Скорость' ||
        sheet == 'Качество' && error == null;
    final initialized = video?.value.isInitialized == true && error == null;
    final hasQuality = streams.isNotEmpty && quality < streams.length;
    final online = sources.isEmpty || sources[source]['name'] != downloadPlayer;
    void open(String title) => setState(() => sheet = title);
    Widget option(String text, VoidCallback fn, {bool selected = false}) =>
        PanelChoice(text, selected: selected, onTap: fn);
    return PlayerPanel(
      header: PanelHeader(
        sheet!,
        closeLabel: 'Закрыть настройки',
        onClose: exit,
        backLabel: 'К настройкам плеера',
        onBack: playerOptions ? () => open('Настройки') : null,
      ),
      child: ListView(
        key: ValueKey(sheet),
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          if (sheet == 'Настройки')
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                children: [
                  if (online)
                    PanelSetting(
                      'Качество',
                      Icons.high_quality_outlined,
                      value: hasQuality
                          ? '${streams[quality]['quality'] ?? 'Авто'}'
                          : error == null
                          ? 'Получаем варианты…'
                          : 'Нет вариантов',
                      onTap: hasQuality ? () => open('Качество') : null,
                    ),
                  PanelSetting(
                    'Скорость',
                    Icons.speed_rounded,
                    value: '${preferences.speed}×',
                    onTap: () => open('Скорость'),
                  ),
                  PanelSetting(
                    'Статистика',
                    Icons.insights_rounded,
                    value: initialized ? null : 'Доступна после запуска видео',
                    onTap: initialized ? () => open('Статистика') : null,
                  ),
                  const Divider(
                    height: 18,
                    indent: 10,
                    endIndent: 10,
                    color: Colors.white12,
                  ),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                    title: const Text(
                      'Автопереход к следующей серии',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    value: preferences.autoNext,
                    onChanged: (value) => changePreferences(
                      preferences.copyWith(autoNext: value),
                    ),
                  ),
                  PanelSetting(
                    openingSettings,
                    Icons.skip_next_rounded,
                    value: preferences.opening.label,
                    onTap: () => open(openingSettings),
                  ),
                  PanelSetting(
                    seekSettings,
                    Icons.fast_forward_rounded,
                    value: '${preferences.seekSeconds} с',
                    onTap: () => open(seekSettings),
                  ),
                  const Divider(
                    height: 18,
                    indent: 10,
                    endIndent: 10,
                    color: Colors.white12,
                  ),
                  VideoBufferSetting(
                    seconds: chosenBuffer,
                    onChanged: savingBuffer
                        ? null
                        : (value) => setState(() => bufferDraft = value),
                    onChangeEnd: applyBuffer,
                  ),
                ],
              ),
            ),
          if (sheet == 'Статистика')
            if (initialized)
              PlaybackStats(video!)
            else
              const ListTile(
                title: Text('Статистика появится после запуска видео'),
              ),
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
                unawaited(changePreferences(preferences.copyWith(speed: rate)));
                setState(() => sheet = null);
                showControls();
              }, selected: rate == preferences.speed),
          if (sheet == 'Качество')
            for (var i = 0; i < streams.length; i++)
              option('${streams[i]['quality']}', () {
                unawaited(
                  changePreferences(
                    preferences.copyWith(quality: '${streams[i]['quality']}'),
                  ),
                );
                if (i == quality && error == null) {
                  unawaited(exit());
                } else {
                  unawaited(switchTo(variant: i));
                }
              }, selected: i == quality),
        ],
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
      header: PanelHeader(
        title,
        closeLabel: 'Закрыть выбор серии',
        onClose: exit,
        detail: title == episodeMenu
            ? '${episode + 1} / ${episodes.length}'
            : null,
        backLabel: 'К списку серий',
        onBack: title == episodeMenu
            ? null
            : () => setState(() => sheet = episodeMenu),
      ),
      shortcuts: [
        if (title == episodeMenu) ...[
          PanelShortcut(
            label: sourceMenu,
            icon: Icons.live_tv_rounded,
            value: '${sources[source]['name']}',
            onTap: () => setState(() => sheet = sourceMenu),
          ),
          PanelShortcut(
            label: voiceMenu,
            icon: Icons.graphic_eq_rounded,
            value: '${dubbers[dub]['name']}',
            onTap: () => setState(() => sheet = voiceMenu),
          ),
        ],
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
    final ready =
        error == null && v?.hasError != true && v?.isInitialized == true;
    final loading = !ready || v?.isBuffering == true;
    final countdown = nextEpisodeSeconds;
    final episodesAvailable = prepared && episodes.isNotEmpty;
    final showHeaderControls = controls || loading;
    final screen = MediaQuery.sizeOf(context).aspectRatio;
    final cover = ready
        ? math.max(screen / v!.aspectRatio, v.aspectRatio / screen)
        : 1.0;
    final maxZoom = cover.clamp(1.0, 4.0);
    return PopScope(
      canPop: leaving,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) exit();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        // Some Android windows cannot rotate, even when landscape was requested.
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (ready)
              Center(
                child: AspectRatio(
                  aspectRatio: v!.aspectRatio,
                  child: Transform.scale(
                    scale: pictureInPicture ? 1 : zoom.clamp(1.0, maxZoom),
                    child: VideoPlayer(video!),
                  ),
                ),
              ),
            if (!pictureInPicture) ...[
              IgnorePointer(
                child: AnimatedOpacity(
                  opacity: showHeaderControls ? 1 : 0,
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
              GestureDetector(
                onScaleStart: (_) => initialZoom = zoom.clamp(1.0, maxZoom),
                onScaleUpdate: (d) {
                  if (!ready || d.pointerCount < 2 || sheet != null) return;
                  setState(
                    () => zoom = (initialZoom * d.scale).clamp(1.0, maxZoom),
                  );
                },
                child: PlayerSeekGestures(
                  controller: error == null ? video : null,
                  pendingPosition: tapSeekPosition,
                  stepSeconds: preferences.seekSeconds,
                  onSeek: seekByTap,
                  onSingleTap: () {
                    if (sheet != null || leaving || loading) return;
                    if (controls) {
                      setState(() => controls = false);
                    } else {
                      showControls();
                    }
                  },
                ),
              ),
              if (error != null || v?.hasError == true)
                Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 48,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          error ??
                              failureMessage(
                                v?.errorDescription,
                                'Ошибка воспроизведения',
                              ),
                          textAlign: TextAlign.center,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (retryTimer != null)
                          Text('Переподключение · попытка $retries из 3'),
                        TextButton(
                          onPressed: () {
                            if (prepared) {
                              unawaited(
                                load(
                                  resumeSaved:
                                      episodes.isEmpty ||
                                      !sessionPositions.containsKey(streamKey),
                                ),
                              );
                            } else {
                              setState(() => error = null);
                              unawaited(prepare());
                            }
                          },
                          child: const Text('Повторить'),
                        ),
                        if (streams.length > 1 && episodes.isNotEmpty)
                          TextButton(
                            onPressed: () => setState(() => sheet = 'Качество'),
                            child: const Text('Выбрать качество'),
                          ),
                        TextButton.icon(
                          onPressed: _copyPlaybackReport,
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          label: const Text('Скопировать отчёт'),
                        ),
                        if (sources.length > 1)
                          TextButton(
                            onPressed: () => setState(() => sheet = sourceMenu),
                            child: const Text('Выбрать источник'),
                          ),
                      ],
                    ),
                  ),
                ),
              ControlTransition(
                visible: showHeaderControls,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SafeArea(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: kMinInteractiveDimension,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Выйти из плеера',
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
                          if (episodesAvailable || !prepared && error == null)
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth:
                                    MediaQuery.sizeOf(context).width * .40,
                              ),
                              child: TextButton(
                                onPressed: episodesAvailable
                                    ? () => setState(() => sheet = episodeMenu)
                                    : null,
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  minimumSize: const Size(48, 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.format_list_numbered_rounded,
                                      size: 19,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        episodesAvailable
                                            ? 'Серия ${current['number']}'
                                            : 'Серии',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const Icon(
                                      Icons.expand_more_rounded,
                                      size: 18,
                                    ),
                                  ],
                                ),
                              ),
                            ),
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
              ),
              if (error == null && v?.hasError != true)
                ControlTransition(
                  visible: controls || loading,
                  child: EpisodeControls(
                    isPlaying: v?.isPlaying == true,
                    isLoading: loading,
                    showEpisodeNavigation: ready && (controls || !loading),
                    onPrevious: adjacent(-1) != null
                        ? () => moveEpisode(-1)
                        : null,
                    onPlayPause: () {
                      retryAutoplay = video?.value.isPlaying != true;
                      unawaited(
                        _control(
                          (v) => v.value.isPlaying ? v.pause() : v.play(),
                        ),
                      );
                      showControls();
                    },
                    onNext: adjacent(1) != null ? () => moveEpisode(1) : null,
                  ),
                ),
              if (ready && loading && !video!.dataSource.startsWith('file:'))
                PlaybackStats(video!, compact: true),
              if (ready)
                ControlTransition(
                  visible: controls,
                  child: PlayerTimeline(
                    video!,
                    pendingPosition: tapSeekPosition,
                    key: ObjectKey(video),
                    chapters: chaptersOf(current['skips'], v!.duration),
                    remaining: remaining,
                    onToggleTime: () {
                      remaining = !remaining;
                      showControls();
                    },
                    onScrub: startScrub,
                    onSeek: seekByTap,
                    onScrubEnd: endScrub,
                  ),
                ),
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
                            padding: const EdgeInsets.only(left: 16, right: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Flexible(
                                  child: Text(
                                    'Следующая серия через $countdown с',
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => setState(cancelNextEpisode),
                                  child: const Text('Отмена'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : OpeningPrompt(
                          clock: opening,
                          visible:
                              ready &&
                              hud &&
                              !scrubbing &&
                              !leaving &&
                              sheet == null,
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
                Entrance(
                  revision: sheet,
                  offset: const Offset(30, 0),
                  child:
                      (sheet == episodeMenu ||
                          sheet == sourceMenu ||
                          sheet == voiceMenu)
                      ? episodeSelection()
                      : menu(),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
