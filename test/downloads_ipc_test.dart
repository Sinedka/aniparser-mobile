import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aniparser_mobile/core/ipc_client.dart';
import 'package:aniparser_mobile/core/failure_message.dart';
import 'package:aniparser_mobile/diagnostics/journal.dart';
import 'package:aniparser_mobile/features/anime/episode_browser.dart';
import 'package:aniparser_mobile/features/downloads/download_queue.dart';
import 'package:aniparser_mobile/features/downloads/downloads_page.dart';
import 'package:aniparser_mobile/features/player/player_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart' show VideoPlayer;
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _RealHttp extends HttpOverrides {}

class _PlaybackPlatform extends VideoPlayerPlatform {
  final sources = <DataSource>[];
  final playing = <int>{};
  final speeds = <double>[];
  final seeks = <(int, Duration)>[];
  final events = <int, StreamController<VideoEvent>>{};

  @override
  Future<void> init() async {}
  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    sources.add(options.dataSource);
    return sources.length;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) {
    final stream = StreamController<VideoEvent>(onCancel: () async {});
    events[playerId] = stream;
    scheduleMicrotask(
      () => stream.add(
        VideoEvent(
          eventType: VideoEventType.initialized,
          duration: const Duration(minutes: 5),
          size: const Size(640, 360),
        ),
      ),
    );
    return stream.stream;
  }

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
  @override
  Future<void> setLooping(int playerId, bool looping) async {}
  @override
  Future<void> setVolume(int playerId, double volume) async {}
  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}
  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {
    speeds.add(speed);
  }

  @override
  Future<void> play(int playerId) async {
    playing.add(playerId);
  }

  @override
  Future<void> pause(int playerId) async {
    playing.remove(playerId);
  }

  @override
  Future<void> dispose(int playerId) async {
    playing.remove(playerId);
    unawaited(events.remove(playerId)?.close());
  }

  @override
  Future<Duration> getPosition(int playerId) async =>
      const Duration(seconds: 41);
  @override
  Future<void> seekTo(int playerId, Duration position) async =>
      seeks.add((playerId, position));
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('aniparser/ipc');

  test('a downloaded poster remains available after going offline', () async {
    final directory = await Directory.systemTemp.createTemp('download-poster-');
    final index = File('${directory.path}/downloads.json');
    final episode = await File('${directory.path}/episode.mp4').create();
    const anime = {'anime_id': 71, 'title': 'Пример'};
    await index.writeAsString(
      jsonEncode([
        {...anime, 'path': episode.path},
      ]),
    );
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final poster = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aB8sAAAAASUVORK5CYII=',
    );
    final cover = {'huge': 'http://127.0.0.1:${server.port}/poster.png'};
    server.listen((request) async {
      request.response.headers.contentType = ContentType('image', 'png');
      request.response.add(poster);
      await request.response.close();
    });
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => index.path,
    );
    addTearDown(() async {
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
      await server.close(force: true);
      await directory.delete(recursive: true);
    });
    final queue = DownloadQueue((_, _) async => {...anime, 'poster': cover});
    addTearDown(queue.dispose);
    await HttpOverrides.runWithHttpOverrides(
      () => queue.cachePoster(anime, lookup: true),
      _RealHttp(),
    );
    final path = queue.posterPath(71);
    expect(path, isNotNull);
    await server.close(force: true);
    final reopened = DownloadQueue(
      (_, _) async => throw UnsupportedError('Offline'),
    );
    addTearDown(reopened.dispose);
    await reopened.ready;
    expect(reopened.posterPath(71), path);
    expect(await File(path!).readAsBytes(), poster);
  }, skip: Platform.isWindows);

  testWidgets(
    'player retries a failed stream and keeps playing when history fails',
    (tester) async {
      for (final name in [
        'ipc',
        'player_settings',
        'player_buffer',
        'player_screen',
        'player_pip',
      ]) {
        final channel = MethodChannel('aniparser/$name');
        binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (_) async => null,
        );
        addTearDown(
          () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          ),
        );
      }
      final oldPlatform = VideoPlayerPlatform.instance;
      final platform = VideoPlayerPlatform.instance = _PlaybackPlatform();
      addTearDown(() => VideoPlayerPlatform.instance = oldPlatform);
      const anime = {'anime_id': 71, 'title': 'Пример', 'save_data': null};
      var requests = 0;
      final queue = DownloadQueue((method, _) async {
        if (method == 'streams') {
          if (++requests == 1)
            throw TimeoutException('https://private.test/?token=secret');
          return [
            {'url': 'https://example.test/1.mp4'},
          ];
        }
        throw const SocketException('Offline');
      });
      addTearDown(queue.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: PlayerPage(
            queue.core,
            anime,
            downloads: queue,
            availableSources: const [
              {
                'name': 'Kodik',
                'dubbers': [
                  {
                    'name': 'Студия',
                    'episodes': [
                      {'number': '1', 'iframe_url': 'https://example.test/1'},
                    ],
                  },
                ],
              },
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Время ожидания'), findsOneWidget);
      expect(find.textContaining('secret'), findsNothing);
      await tester.tap(find.text('Повторить'));
      await tester.pumpAndSettle();
      expect(platform.sources, hasLength(1));
      expect(find.text('Повторить'), findsNothing);
      platform.events.values.single.addError(
        PlatformException(
          code: 'VideoError',
          message: 'HTTP 403 https://test/?token=secret',
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Источник отклонил'), findsOneWidget);
      expect(find.textContaining('secret'), findsNothing);
      expect(find.text('Повторить'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  _PlaybackPlatform installPlayer() {
    for (final name in [
      'ipc',
      'player_settings',
      'player_buffer',
      'player_screen',
      'player_pip',
    ]) {
      final channel = MethodChannel('aniparser/$name');
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (_) async => null,
      );
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
    }
    final oldPlatform = VideoPlayerPlatform.instance;
    final platform = VideoPlayerPlatform.instance = _PlaybackPlatform();
    addTearDown(() => VideoPlayerPlatform.instance = oldPlatform);
    return platform;
  }

  Widget onlinePlayer({bool failFirst = false}) {
    var attempts = 0;
    return PlayerPage(
      (method, args) async {
        if (method != 'streams') return null;
        if (failFirst && attempts++ == 0)
          throw const CoreFailure('network', 503);
        return [
          {'url': 'https://example.test/1.mp4'},
        ];
      },
      const {
        'anime_id': 42,
        'title': 'Пример',
        'save_data': {
          'player': 'Kodik',
          'dubber': 'Студия',
          'episode': '1',
          'time': 120,
        },
        'players': [
          {
            'name': 'Kodik',
            'dubbers': [
              {
                'name': 'Студия',
                'episodes': [
                  {'number': '1', 'iframe_url': 'https://example.test/1'},
                ],
              },
            ],
          },
        ],
      },
    );
  }

  testWidgets('first automatic retry keeps saved position after HTTP 503', (
    tester,
  ) async {
    final platform = installPlayer();
    await tester.pumpWidget(MaterialApp(home: onlinePlayer(failFirst: true)));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(platform.seeks, [(1, const Duration(seconds: 120))]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('runtime error is recorded once without the media URL', (
    tester,
  ) async {
    final platform = installPlayer();
    await tester.pumpWidget(MaterialApp(home: onlinePlayer()));
    await tester.pumpAndSettle();
    appJournal.clear();
    for (var i = 0; i < 2; i++) {
      platform.events[1]!.addError(
        PlatformException(
          code: 'VideoError',
          message: 'HTTP 403 https://private.test/secret',
        ),
      );
      await tester.pump();
    }
    expect(
      appJournal.entries.where(
        (e) => e.message.contains('ошибка воспроизведения'),
      ),
      hasLength(1),
    );
    expect(
      appJournal.entries.any((e) => e.message.contains('private.test')),
      isFalse,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'covering a player pauses it and leaves PiP to only the visible player',
    (tester) async {
      final platform = installPlayer();
      final nav = GlobalKey<NavigatorState>();
      final hints = <Object?>[];
      const pip = MethodChannel('aniparser/player_pip');
      binding.defaultBinaryMessenger.setMockMethodCallHandler(pip, (
        call,
      ) async {
        hints.add(call.arguments);
        return null;
      });
      await tester.pumpWidget(
        MaterialApp(navigatorKey: nav, home: onlinePlayer()),
      );
      await tester.pumpAndSettle();
      expect(platform.playing, {1});
      unawaited(
        nav.currentState!.push<void>(
          MaterialPageRoute(builder: (_) => const Scaffold()),
        ),
      );
      await tester.pumpAndSettle();
      expect(platform.playing, isEmpty);
      expect(hints.last, isNull);
      unawaited(
        nav.currentState!.push<void>(
          MaterialPageRoute(builder: (_) => onlinePlayer()),
        ),
      );
      await tester.pumpAndSettle();
      expect(platform.playing, {2});
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      expect(platform.playing, isEmpty);
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      expect(platform.playing, {1});
      expect(hints.last, isNotNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  for (final scenario in [
    'sparse downloads',
    'removed player',
    'failed speed update',
    'countdown after double tap',
    'buffering after double tap',
    'opening after double tap',
    'long scrub',
    'settings during loading',
    'remaining time',
    'network recovery',
    'pinch to fill',
    'stream preloading',
    'chapter preloading',
    'playback statistics',
  ]) {
    testWidgets('player handles $scenario', (tester) async {
      final platform = installPlayer();
      const tools = MethodChannel('aniparser/playback_tools');
      final requests = <MethodCall>[];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(tools, (
        call,
      ) async {
        requests.add(call);
        if (call.method == 'stats')
          return {
            'codec': 'avc1',
            'rate': 1048576,
            'bitrate': 4000000,
            'width': 1280,
            'height': 720,
            'fps': 24.0,
            'buffer': 14000,
          };
        return null;
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          tools,
          null,
        ),
      );
      if (scenario == 'failed speed update') {
        // Android can ignore the landscape request in a constrained window.
        tester.view.physicalSize = const Size(360, 760);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
      }
      final anime = {
        'anime_id': 71,
        'title': 'Пример',
        'save_data': scenario == 'removed player'
            ? {
                'player': 'Aksor',
                'dubber': 'Студия',
                'episode': '3',
                'time': 37,
              }
            : null,
      };
      final pending = Completer<List<Map<String, dynamic>>>();
      final queue = DownloadQueue(
        (method, args) async => switch (method) {
          'streams' when scenario == 'settings during loading' =>
            await pending.future,
          'streams' => [
            {'url': args['iframe']},
          ],
          'change' || 'progress' => true,
          'updateAppSettings' => throw StateError('write failed'),
          _ => null,
        },
      );
      addTearDown(queue.dispose);
      if (scenario == 'sparse downloads') {
        for (final n in ['1', '3']) {
          final path = '/downloads/$n.mp4';
          queue.saved[path] = {
            ...anime,
            'episode': n,
            'player': 'Kodik',
            'dubber': 'Студия',
            'path': path,
          };
        }
      }
      await tester.pumpWidget(
        MaterialApp(
          home: PlayerPage(
            queue.core,
            anime,
            downloads: queue,
            availableSources: [
              {
                'name': 'Kodik',
                'dubbers': [
                  {
                    'name': 'Студия',
                    'episodes': [
                      for (final n in ['1', '2', '3'])
                        {
                          'number': n,
                          'iframe_url': 'https://example.test/$n',
                          if (scenario == 'opening after double tap' ||
                              scenario == 'chapter preloading')
                            'skips': {
                              'opening': {'time': 35, 'length': 90},
                              'ending': {'time': 206, 'length': 45},
                            },
                        },
                    ],
                  },
                ],
              },
            ],
          ),
        ),
      );
      if (scenario == 'settings during loading') {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tapAt(const Offset(700, 300));
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.text('Пример'), findsOneWidget);
        expect(find.text('Серия 1').hitTestable(), findsOneWidget);
        await tester.tap(find.byTooltip('Настройки плеера'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Получаем варианты…'), findsOneWidget);
        await tester.tap(find.text('Скорость'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('1.5×').hitTestable(), findsOneWidget);
        pending.complete([
          {'url': 'https://example.test/1', 'quality': '720'},
        ]);
        await tester.pumpAndSettle();
        expect(find.text('1.5×').hitTestable(), findsOneWidget);
        await tester.tap(find.byTooltip('К настройкам плеера'));
        await tester.pumpAndSettle();
        expect(find.text('720'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        return;
      }
      await tester.pumpAndSettle();
      if (scenario.endsWith('after double tap')) {
        await tester.pump(const Duration(milliseconds: 500));
        for (var i = 0; i < 2; i++) {
          await tester.tapAt(const Offset(700, 300));
          await tester.pump(const Duration(milliseconds: 90));
        }
        expect(platform.seeks.last.$2, const Duration(seconds: 51));
        await tester.pump(const Duration(seconds: 1));
        expect(find.byTooltip('Настройки плеера'), findsNothing);
        final events = platform.events[1]!;
        expect(find.textContaining('Вернуться к'), findsNothing);
        if (scenario == 'countdown after double tap') {
          events.add(VideoEvent(eventType: VideoEventType.completed));
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(find.text('Следующая серия через 4 с'), findsOneWidget);
          await tester.tap(find.text('Отмена'));
          await tester.pump(const Duration(seconds: 6));
          expect(platform.sources, hasLength(1));
          expect(find.text('Отмена'), findsNothing);
        } else if (scenario == 'buffering after double tap') {
          events.add(VideoEvent(eventType: VideoEventType.bufferingStart));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 220));
          expect(find.byType(CircularProgressIndicator), findsOneWidget);
          expect(find.text('Серия 1').hitTestable(), findsOneWidget);
          expect(
            find.byTooltip('Настройки плеера').hitTestable(),
            findsOneWidget,
          );
          events.add(VideoEvent(eventType: VideoEventType.bufferingEnd));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 220));
          expect(find.byType(CircularProgressIndicator), findsNothing);
        } else {
          await tester.pumpAndSettle();
          await tester.tap(find.byTooltip('Отменить пропуск').hitTestable());
          await tester.pumpAndSettle();
          expect(
            find.byTooltip('Отменить пропуск').hitTestable(),
            findsNothing,
          );
        }
      } else if (scenario == 'remaining time') {
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('5:00'));
        await tester.pump();
        expect(find.text('−4:19'), findsOneWidget);
        await tester.tap(find.text('−4:19'));
        await tester.pump();
        expect(find.text('5:00'), findsOneWidget);
      } else if (scenario == 'network recovery') {
        await tester.pump(const Duration(milliseconds: 500));
        platform.events[1]!.addError(
          PlatformException(
            code: 'VideoError',
            message: 'ERROR_CODE_IO_NETWORK_CONNECTION_FAILED',
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(find.textContaining('Переподключение'), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
        await tester.pumpAndSettle();
        expect(platform.sources, hasLength(2));
        expect(platform.seeks, contains((2, const Duration(seconds: 41))));
      } else if (scenario == 'chapter preloading') {
        final v = tester
            .widget<VideoPlayer>(find.byType(VideoPlayer))
            .controller;
        for (final time in [20, 21, 183, 184]) {
          v.value = v.value.copyWith(position: Duration(seconds: time));
          await tester.pump();
        }
        expect(
          requests
              .where((c) => c.method == 'preload')
              .map((c) => c.arguments['ms']),
          [125000, 251000],
        );
      } else if (scenario == 'stream preloading') {
        final v = tester
            .widget<VideoPlayer>(find.byType(VideoPlayer))
            .controller;
        v.value = v.value.copyWith(position: const Duration(seconds: 255));
        await tester.pump();
        final warm = requests.singleWhere((c) => c.method == 'preload');
        expect(warm.arguments['url'], 'https://example.test/2');
        expect(platform.sources, hasLength(1));
      } else if (scenario == 'playback statistics') {
        await tester.tap(find.byTooltip('Настройки плеера'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Статистика'));
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));
        await tester.pump();
        expect(find.text('1280 × 720'), findsOneWidget);
        expect(find.text('avc1'), findsOneWidget);
        expect(find.text('1.0 МБ/с'), findsOneWidget);
      } else if (scenario == 'pinch to fill') {
        final a = await tester.startGesture(const Offset(300, 170), pointer: 5);
        final b = await tester.startGesture(const Offset(500, 170), pointer: 6);
        await a.moveBy(const Offset(-80, 0));
        await b.moveBy(const Offset(80, 0));
        await tester.pump();
        final transform = tester.widget<Transform>(
          find
              .ancestor(
                of: find.byType(VideoPlayer),
                matching: find.byType(Transform),
              )
              .first,
        );
        expect(transform.transform.storage.first, greaterThan(1));
        await a.up();
        await b.up();
        await tester.pump(const Duration(milliseconds: 500));
        expect(platform.seeks, isEmpty);
      } else if (scenario == 'long scrub') {
        final bar = tester.getCenter(
          find.byType(LinearProgressIndicator).first,
        );
        final gesture = await tester.startGesture(bar);
        await gesture.moveBy(const Offset(40, 0));
        await tester.pump();
        await gesture.moveBy(const Offset(50, 0));
        await tester.pump(const Duration(seconds: 4));
        expect(platform.seeks, isEmpty);
        expect(requests.any((call) => call.method == 'preview'), isFalse);
        expect(find.byTooltip('Настройки плеера'), findsOneWidget);
        await gesture.up();
        await tester.pumpAndSettle();
        expect(platform.seeks, hasLength(1));
        expect(find.byTooltip('Пауза'), findsOneWidget);
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Настройки плеера'), findsNothing);
      } else if (scenario == 'sparse downloads') {
        expect(platform.sources.single.sourceType, DataSourceType.file);
        platform.events[1]!.add(
          VideoEvent(eventType: VideoEventType.completed),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();
        expect(platform.sources.last.uri, 'https://example.test/2');
      } else if (scenario == 'removed player') {
        expect(platform.sources.single.uri, 'https://example.test/3');
        expect(platform.seeks, contains((1, const Duration(seconds: 37))));
      } else {
        await tester.tap(find.byTooltip('Настройки плеера'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Скорость'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('1.5×'));
        await tester.pump();
        expect(
          find.text('Не удалось сохранить настройки плеера'),
          findsOneWidget,
        );
        expect(platform.speeds, isNot(contains(1.5)));
      }
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('a finished download switches the open episode to download', (
    tester,
  ) async {
    final platform = installPlayer();
    const skips = {
      'opening': {'time': 60, 'length': 90},
      'ending': {'time': 260, 'length': 30},
    };
    const anime = {
      'anime_id': 71,
      'title': 'Пример',
      'save_data': null,
      'players': [
        {
          'name': 'Kodik',
          'dubbers': [
            {
              'name': 'Студия',
              'episodes': [
                {
                  'number': '1',
                  'iframe_url': 'https://example.test/1',
                  'skips': skips,
                },
              ],
            },
          ],
        },
      ],
    };
    final queue = DownloadQueue(
      (method, _) async => switch (method) {
        'streams' => [
          {'url': 'https://example.test/1.mp4'},
        ],
        'change' || 'progress' => true,
        'downloadVideos' => 8,
        'getDownloadStatus' => {
          'state': 'completed',
          'remaining': 0,
          'files': ['/downloads/1.mp4'],
        },
        _ => throw UnsupportedError(method),
      },
    );
    addTearDown(queue.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerPage(
          queue.core,
          anime,
          downloads: queue,
          availableSources: const [
            {
              'name': 'Kodik',
              'dubbers': [
                {
                  'name': 'Студия',
                  'episodes': [
                    {'number': '1', 'iframe_url': 'https://example.test/1'},
                  ],
                },
              ],
            },
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    expect(platform.sources.single.sourceType, DataSourceType.network);
    await queue.enqueue(anime, 'Kodik', 'Студия', ['1']);
    await tester.pump(const Duration(milliseconds: 250));
    expect(queue.saved.values.single['episode'], '1');
    expect(queue.saved.values.single['skips'], skips);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(platform.sources.last.sourceType, DataSourceType.file);
    expect(platform.seeks, contains((2, const Duration(seconds: 41))));
    await tester.tap(find.widgetWithText(TextButton, 'Серия 1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Плеер'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ListTile>(find.widgetWithText(ListTile, 'download'))
          .selected,
      isTrue,
    );
    await tester.tap(find.byTooltip('К списку серий'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Озвучка'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ListTile>(find.widgetWithText(ListTile, 'Kodik, Студия'))
          .selected,
      isTrue,
    );
    await tester.pumpWidget(const SizedBox());
  });

  for (final (selectAll, ordered) in [
    (false, false),
    (true, false),
    (true, true),
  ]) {
    testWidgets(
      'downloads page queues ${selectAll ? 'all' : 'several'} episodes, sequential=$ordered',
      (tester) async {
        binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (_) async => null,
        );
        addTearDown(() {
          binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          );
        });
        final expected = ordered
            ? ['1', '2', '10']
            : selectAll
            ? ['1', '2', '3']
            : ['1', '3'];
        final requests = <Object?>[];
        final queue = DownloadQueue((method, args) async {
          switch (method) {
            case 'downloadVideos':
              requests.add(args);
              return 5;
            case 'getDownloadStatus':
              return {
                'state': 'completed',
                'remaining': 0,
                'files': [
                  for (final episode in expected) '/downloads/$episode.mp4',
                ],
              };
            default:
              throw UnsupportedError(method);
          }
        });
        addTearDown(queue.dispose);
        await tester.pumpWidget(
          DownloadScope(
            queue,
            child: MaterialApp(
              home: Scaffold(
                body: EpisodeBrowser(
                  core: queue.core,
                  anime: const {'anime_id': 71, 'title': 'Пример'},
                  sources: [
                    {
                      'name': 'Kodik',
                      'dubbers': [
                        {
                          'name': 'Озвучка',
                          'episodes': [
                            for (final number
                                in ordered ? ['10', '2', '1'] : ['1', '2', '3'])
                              {'number': number},
                          ],
                        },
                      ],
                    },
                  ],
                  onPlaybackClosed: () {},
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Скачать'));
        await tester.pumpAndSettle();
        expect(find.text('Загрузки'), findsOneWidget);
        expect(find.text('Выбор серий'), findsOneWidget);
        expect(requests, isEmpty);
        final checkbox = find.widgetWithText(
          CheckboxListTile,
          'Скачивать по порядку просмотра',
        );
        expect(tester.widget<CheckboxListTile>(checkbox).value, isFalse);
        if (ordered) {
          await tester.tap(checkbox);
          await tester.pump();
        }
        for (final label
            in (selectAll ? ['Выбрать все'] : ['Серия 1', 'Серия 3'])) {
          await tester.tap(find.widgetWithText(CheckboxListTile, label));
          await tester.pump();
        }
        await tester.tap(find.text('Скачать (${expected.length})'));
        await tester.pumpAndSettle();
        expect(requests, [
          {
            'id': 71,
            'player': 'Kodik',
            'dubber': 'Озвучка',
            'episodes': expected,
            if (ordered) 'sequential': true,
          },
        ]);
        expect(find.text('Серии добавлены в очередь'), findsOneWidget);
        expect(
          DefaultTabController.of(tester.element(find.byType(TabBar))).index,
          1,
        );
        expect(find.text('Серия ${expected.last} · Озвучка'), findsOneWidget);
      },
    );
  }

  testWidgets('a download opens live progress for each episode', (
    tester,
  ) async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => null,
    );
    addTearDown(
      () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    final queue = DownloadQueue((_, _) async => throw UnsupportedError('IPC'));
    addTearDown(queue.dispose);
    final job = DownloadJob({'title': 'Пример'}, 'Kodik', 'Озвучка', ['1', '2'])
      ..state = 'running'
      ..remaining = 1
      ..progress = const [
        EpisodeProgress('completed'),
        EpisodeProgress(
          'running',
          position: 15,
          duration: 60,
          bytes: 15 * 1048576,
          speed: 2,
        ),
      ];
    queue.jobs.add(job);
    await tester.pumpWidget(
      DownloadScope(queue, child: const MaterialApp(home: DownloadsPage())),
    );
    await tester.pumpAndSettle();
    expect(find.text('63% · 2.0 МБ/с · Осталось 23 с'), findsOneWidget);
    await tester.tap(find.text('Пример · Озвучка'));
    await tester.pumpAndSettle();
    expect(find.text('Серия 1'), findsOneWidget);
    expect(find.text('Скачана'), findsOneWidget);
    expect(find.text('Серия 2'), findsOneWidget);
    expect(find.text('25% · 2.0 МБ/с · Осталось 23 с'), findsOneWidget);
  });

  test(
    'Android imports background results and retries only missing episodes',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'background-queue-',
      );
      final index = File('${directory.path}/downloads.json');
      final completed = await File('${directory.path}/2.mp4').create();
      final starts = <bool>[];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'downloadIndex') return index.path;
        expect(call.method, 'startDownloads');
        starts.add(call.arguments as bool);
        return null;
      });
      addTearDown(() async {
        binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
        await directory.delete(recursive: true);
      });
      DownloadQueue open() => DownloadQueue(
        (_, _) async => throw StateError('Offline'),
        background: true,
      );
      final original = open();
      await original.enqueue(
        {'anime_id': 71, 'title': 'Пример'},
        'Kodik',
        'Озвучка',
        ['1', '2'],
        sequential: true,
      );
      final file = original.jobs.single.journal!;
      original.dispose();
      final data =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      expect(data['episodes'], ['1', '2']);
      expect(data['state'], 'queued');
      expect(data['sequential'], isTrue);
      await file.writeAsString(
        jsonEncode({
          ...data,
          'state': 'waiting',
          'files': [null, completed.path],
        }),
      );
      final waiting = open();
      await waiting.ready;
      expect(waiting.jobs.single.state, 'waiting');
      expect(waiting.saved.values.single['episode'], '2');
      waiting.dispose();

      await file.writeAsString(
        jsonEncode({
          ...data,
          'state': 'failed',
          'files': [null, completed.path],
          'error': 'Обрыв',
        }),
      );
      final reopened = open();
      await reopened.ready;
      final failed = reopened.jobs.single;
      expect(failed.error, 'Обрыв');
      expect(failed.remaining, 1);
      expect(failed.progress.last.state, 'completed');
      await reopened.enqueue(
        failed.anime,
        failed.player,
        failed.dubber,
        failed.episodes,
        replacing: failed,
      );
      final retry = reopened.jobs.single.journal!;
      reopened.dispose();
      expect(await file.exists(), isFalse);
      final request = jsonDecode(await retry.readAsString());
      expect(request['episodes'], ['1']);
      expect(request['sequential'], isTrue);
      expect(starts, [true, false, true]);
      final first = await File('${directory.path}/1.mp4').create();
      await retry.writeAsString(
        jsonEncode({
          ...request as Map,
          'state': 'completed',
          'files': [first.path],
        }),
      );
      final finished = open();
      await finished.ready;
      expect(finished.jobs, isEmpty);
      expect(
        finished.forAnime(71).map((e) => e['episode']),
        unorderedEquals(['1', '2']),
      );
      expect(await retry.exists(), isFalse);
      expect(jsonDecode(await index.readAsString()), hasLength(2));
      expect(starts, hasLength(3));
      finished.dispose();
    },
  );

  test(
    'retains the playable part of a failed core job across app launches',
    () async {
      final directory = await Directory.systemTemp.createTemp('downloads-ipc-');
      final index = '${directory.path}/downloads.json';
      final movie = await File('${directory.path}/2.mp4').create();
      final endpoint = '${directory.path}/core.sock';
      final server = await ServerSocket.bind(
        InternetAddress(endpoint, type: InternetAddressType.unix),
        0,
      );
      final requests = <Object?>[];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        expect(call.method, 'downloadIndex');
        return index;
      });
      addTearDown(() async {
        binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
        await server.close();
        await directory.delete(recursive: true);
      });
      server.listen((socket) async {
        await for (final line
            in socket
                .cast<List<int>>()
                .transform(utf8.decoder)
                .transform(const LineSplitter())) {
          final request = jsonDecode(line);
          requests.add(request);
          final result = request['method'] == 'downloadVideos'
              ? {'job_id': 9}
              : {
                  'job_id': 9,
                  'state': 'failed',
                  'remaining': 0,
                  'error': 'Video unavailable',
                  'files': [null, movie.path],
                };
          socket.writeln(
            jsonEncode({'id': request['id'], 'ok': true, ...result}),
          );
        }
        await socket.close();
      });

      final client = IpcClient(endpoint);
      addTearDown(client.disconnected);
      final queue = DownloadQueue(client.call);
      addTearDown(queue.dispose);
      final failed = Completer<void>();
      queue.addListener(() {
        if (queue.jobs.firstOrNull?.state == 'failed' && !failed.isCompleted) {
          failed.complete();
        }
      });
      await queue.enqueue(
        {'anime_id': 71, 'title': 'Пример'},
        'Kodik',
        'Озвучка',
        ['1', '2'],
      );
      await failed.future.timeout(const Duration(seconds: 5));
      expect(queue.jobs.single.error, 'Video unavailable');
      expect(queue.saved.values.single['episode'], '2');
      expect(requests, [
        {
          'id': 1,
          'method': 'downloadVideos',
          'anime_id': 71,
          'player': 'Kodik',
          'dubber': 'Озвучка',
          'episodes': ['1', '2'],
        },
        {'id': 2, 'method': 'getDownloadStatus', 'job_id': 9},
      ]);

      final reopened = DownloadQueue(
        (_, _) async => throw StateError('Offline'),
      );
      addTearDown(reopened.dispose);
      await reopened.ready;
      expect(reopened.saved, queue.saved);
      expect(reopened.jobs, isEmpty);
    },
    skip: Platform.isWindows,
  );
}
