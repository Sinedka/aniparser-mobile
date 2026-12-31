import 'dart:convert';
import 'dart:io';

import 'package:aniparser_mobile/features/downloads/download_queue.dart';
import 'package:aniparser_mobile/features/downloads/downloads_page.dart';
import 'package:aniparser_mobile/shared/widgets/diagnostic_report.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('aniparser/ipc');
  const anime = {'title': 'Пример', 'anime_id': 47};
  final messenger = binding.defaultBinaryMessenger;
  late Directory root;
  late File index;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('mobile-controls-');
    index = File('${root.path}/index.json');
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => switch (call.method) {
        'downloadIndex' => index.path,
        'downloadStorage' => {
          'free': 2048,
          'total': 4096,
          'version': '0.1.0',
          'sdk': 34,
        },
        _ => throw UnsupportedError(call.method),
      },
    );
  });
  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    await root.delete(recursive: true);
  });

  test(
    'recover missing entries from native records after corrupt index',
    () async {
      await index.writeAsString('{broken');
      await File('${root.path}/offline-anime-47.json').create();
      final video = await File('${root.path}/episode.mp4')
          .writeAsBytes([1, 2, 3]);
      final queue = DownloadQueue((method, args) async {
        expect(method, 'listDownloads');
        return [
          {
            ...anime,
            'player': 'Kodik',
            'dubber': 'Студия',
            'episode': '2',
            'path': video.path,
          },
        ];
      }, background: true);
      addTearDown(queue.dispose);
      await queue.ready;
      expect(queue.playable.single['size'], 3);
      expect(jsonDecode(await index.readAsString()).single['path'], video.path);
    },
  );

  test(
    'Legacy watched flags survive a failed IPC write and migrate on restart',
    () async {
      final path = (await File('${root.path}/episode.mp4').create()).path;
      await File('${root.path}/offline-anime-47.json').create();
      final entry = {
        ...anime,
        'path': path,
        'player': 'Kodik',
        'dubber': 'Студия',
        'episode': '1',
      };
      await index.writeAsString(
        jsonEncode([
          {...entry, 'watched': true},
        ]),
      );
      final updates = <bool>[];
      var stored = false;
      Future<dynamic> core(String method, Map<String, dynamic> args) async {
        if (method == 'listDownloads')
          return [
            {...entry, 'watched': stored},
          ];
        expect(method, 'setDownloadWatched');
        expect(args['paths'], [path]);
        updates.add(args['watched']);
        if (updates.length == 1)
          throw const SocketException('service restarting');
        stored = args['watched'];
        return {'ok': true};
      }

      final first = DownloadQueue(core, background: true);
      await first.ready;
      expect(first.playable.single['watched'], true);
      first.dispose();
      final second = DownloadQueue(core, background: true);
      await second.ready;
      expect(stored, true);
      await second.setWatched(second.playable, false);
      expect(stored, false);
      expect(updates, [true, true, false]);
      second.dispose();
      await index.delete();
      final restored = DownloadQueue(core, background: true);
      await restored.ready;
      expect(restored.playable.single['watched'], false);
      restored.dispose();
    },
  );

  test(
    'aggregate ETA uses all remaining sizes even without per-stream ETA',
    () {
      final running = EpisodeProgress.fromCore({
        'state': 'running',
        'bytes': 250,
        'total_bytes': 1000,
        'bytes_per_second': 50,
      });
      expect(running.fraction, .25);
      expect(running.secondsLeft, 15);
      expect(
        queueSecondsLeft([
          running,
          const EpisodeProgress(
            'running',
            totalBytes: 1500,
            bytes: 500,
            networkSpeed: 25,
          ),
          const EpisodeProgress('queued', totalBytes: 2000),
          const EpisodeProgress('paused', totalBytes: 900),
          const EpisodeProgress('completed', totalBytes: 400),
        ]),
        closeTo(50, .01),
      );
      expect(queueSecondsLeft([running, const EpisodeProgress('queued')]), 35);
    },
  );

  test(
    'Android requests metadata for the selection in playback order',
    () async {
      final queue = DownloadQueue((_, _) async => null, background: true);
      addTearDown(queue.dispose);
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'downloadIndex') return index.path;
        return null;
      });
      await queue.enqueue(
        {
          ...anime,
          'players': [
            {
              'name': 'Kodik',
              'dubbers': [
                {
                  'name': 'Студия',
                  'episodes': [
                    for (final n in ['3', '2', '1'])
                      {'number': n, 'iframe_url': 'https://example.test/$n'},
                  ],
                },
              ],
            },
          ],
        },
        'Kodik',
        'Студия',
        ['1', '3'],
        sequential: true,
      );
      final journal = queue.jobs.single.journal!;
      final data = jsonDecode(await journal.readAsString());
      expect(data['iframes'], [
        'https://example.test/1',
        'https://example.test/3',
      ]);
    },
  );

  test('ETA uses median completed file size for waiting episodes only', () {
    final job = DownloadJob(anime, 'Kodik', 'Студия', [
      '4',
      '5',
      '6',
      '7',
      '8',
      '9',
    ]);
    final file = {
      ...anime,
      'player': 'Kodik',
      'dubber': 'Студия',
      'quality': '720',
      'size': 99999,
    };
    job.updateProgress(
      const [
        EpisodeProgress(
          'running',
          totalBytes: 300,
          bytes: 100,
          networkSpeed: 10,
        ),
        EpisodeProgress(
          'queued',
          totalBytes: 44 * 1073741824.0,
          quality: '720',
        ),
        EpisodeProgress('next', bytes: 50, quality: '720'),
        EpisodeProgress('queued', totalBytes: 100, exactSize: true),
        EpisodeProgress('paused'),
        EpisodeProgress('failed'),
      ],
      [
        for (final n in [180, 200, 600]) {...file, 'size': n},
        {...file, 'quality': '1080'},
        {...file, 'anime_id': 48},
        {...file, 'player': 'Другой'},
        {...file, 'dubber': 'Другая'},
      ],
    );
    expect(job.usesHistory, isTrue);
    expect(job.progress[1].totalBytes, 200);
    expect(job.progress[2].fraction, .25);
    expect(job.progress[3].totalBytes, 100);
    expect(job.secondsLeft, closeTo(65, .001));
    job.updateProgress(
      const [EpisodeProgress('running', bytes: 100, networkSpeed: 5)],
      [
        file,
        {...file, 'size': 1},
      ],
    );
    expect(job.secondsLeft, 9980);
  });

  test('ordered ETA includes queued episodes and excludes cancellations', () {
    final job =
        DownloadJob(anime, 'Kodik', 'Студия', [
            '1',
            '2',
            '3',
            '4',
          ], sequential: true)
          ..progress = const [
            EpisodeProgress(
              'running',
              downloadedFraction: 0.5,
              estimatedSeconds: 20,
            ),
            EpisodeProgress('queued'),
            EpisodeProgress('next', downloadedFraction: 0.25),
            EpisodeProgress('cancelled'),
          ];
    expect(job.total, 3);
    expect(job.secondsLeft, 90);
  });

  test('overlapping submissions reserve each active episode once', () async {
    final calls = <Object?>[];
    final queue = DownloadQueue((method, args) async {
      if (method == 'downloadVideos') {
        calls.add(args['episodes']);
        return calls.length;
      }
      return {
        'state': 'running',
        'files': List.filled(args['job_id'] == 1 ? 2 : 1, null),
      };
    });
    addTearDown(queue.dispose);
    await Future.wait([
      queue.enqueue(anime, 'Kodik', 'Студия', ['1', '2']),
      queue.enqueue(anime, 'Kodik', 'Студия', ['2', '3']),
    ]);
    expect(calls, [
      ['1', '2'],
      ['3'],
    ]);
    await expectLater(
      queue.enqueue(anime, 'Aksor Player', 'Студия', ['4']),
      throwsStateError,
    );
  });

  test(
    'sizes and watched state survive restart, cleanup protects the queue',
    () async {
      final files = <String>[];
      for (final n in ['1', '2', '3']) {
        final file = await File('${root.path}/$n.mp4')
            .writeAsBytes(List.filled(1024, 0));
        files.add(file.path);
      }
      await index.writeAsString(
        jsonEncode([
          for (var i = 0; i < files.length; i++)
            {
              ...anime,
              'path': files[i],
              'player': 'Kodik',
              'dubber': 'Студия',
              'episode': '${i + 1}',
            },
        ]),
      );
      final queue = DownloadQueue((_, _) async => null);
      await queue.ready;
      await queue.markWatched(47, 'Kodik', 'Студия', '1');
      await queue.markWatched(47, 'Kodik', 'Студия', '3');
      await queue.markWatched(47, 'Kodik', 'Другая', '2');
      queue.dispose();
      final deleted = <String>[];
      final other = DownloadQueue((method, args) async {
        expect(method, 'removeDownload');
        final path = args['path'] as String;
        deleted.add(path);
        await File(path).delete();
        return {'ok': true};
      }, background: true);
      addTearDown(other.dispose);
      await other.ready;
      await other.refreshStorage();
      expect(other.availableBytes, 2048);
      expect(other.saved.values.every((item) => item['size'] == 1024), isTrue);
      other.jobs.add(DownloadJob(anime, 'Kodik', 'Студия', ['3']));
      final watched = other.playable
          .where((item) => item['watched'] == true)
          .toList();
      expect(watched, hasLength(2));
      expect(await other.deleteFiles(watched), 1);
      expect(deleted, [files.first]);
      expect(other.saved.keys, files.skip(1));
      expect(jsonDecode(await index.readAsString()), hasLength(2));
      expect(await File(files.last).exists(), isTrue);
    },
  );

  test(
    'commands address original indices and are acknowledged by the service',
    () async {
      final dir = await Directory('${root.path}/download-queue').create();
      final journal = File('${dir.path}/job.json');
      final video = await File('${root.path}/done.mp4').create();
      final data = <String, dynamic>{
        'anime': anime,
        'player': 'Kodik',
        'dubber': 'Студия',
        'episodes': ['1', '3', '10'],
        'files': [video.path, null, null],
        'state': 'paused',
        'sequential': true,
        'paused': {'1': true, '2': true},
        'details': {
          '1': {'quality': '720', 'fraction': 0.45, 'bytes': 4096},
          '2': {'duration': 1435, 'total_bytes': 44 * 1024 * 1024 * 1024},
        },
      };
      await journal.writeAsString(jsonEncode(data));
      final events = <String>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'downloadIndex') return index.path;
        if (call.method == 'downloadStorage') return null;
        expect(call.method, 'startDownloads');
        final file = File('${journal.path}.command');
        final command = jsonDecode(await file.readAsString());
        final target = command['index'];
        events.add("${command['action']}:${target ?? 'all'}");
        if (command['action'] == 'cancel') {
          data['state'] = 'cancelled';
          data['cancelled'] = {'1': true, '2': true};
        } else if (command['action'] == 'next') {
          data['priority'] = {'2': command['order']};
          data['paused'] = {'1': true};
          data['state'] = 'queued';
        } else if (command['action'] == 'pause') {
          expect(command['indices'], [1, 2]);
          data['paused'] = {'1': true, '2': true};
          data['state'] = 'paused';
        } else {
          data['paused'] = {'2': true};
          data['state'] = 'queued';
        }
        await journal.writeAsString(jsonEncode(data));
        await file.delete();
        return null;
      });
      final queue = DownloadQueue((_, _) async => null, background: true);
      await queue.ready;
      final job = queue.jobs.single;
      expect(job.paused, isTrue);
      expect(job.progress[2].totalBytes, isNull);
      expect(job.progress[2].duration, 1435);
      expect(job.progress[1].quality, '720');
      expect(job.progress[1].fraction, 0.45);
      expect(job.progress[1].bytes, 4096);
      expect(job.progress[1].bytesPerSecond, isNull);
      expect(job.completed, 1);
      await queue.control(job, 'next', index: 2);
      expect(
        jsonDecode(await journal.readAsString())['priority']['2'],
        isPositive,
      );
      await queue.control(job, 'pause', indices: {1, 2});
      await queue.control(job, 'resume', index: 1);
      await queue.control(job, 'cancel');
      expect(events, ['next:2', 'pause:all', 'resume:1', 'cancel:all']);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      expect(queue.jobs, isEmpty);
      expect(queue.playable.single['episode'], '1');
      expect(await video.exists(), isTrue);
      queue.dispose();
    },
  );

  test(
    'the clipboard report identifies an episode without paths or tokens',
    () {
      final report = diagnosticReport(
        operation: 'Просмотр',
        anime: anime,
        episode: '7',
        player: 'Kodik',
        dubber: 'Студия',
        quality: '1080p',
        status: 503,
        reason: 'Сервер недоступен',
        position: const Duration(seconds: 90),
      );
      for (final value in [
        'Пример',
        '7',
        'Kodik',
        'Студия',
        '1080p',
        '503',
        '90 с',
        'Сервер недоступен',
      ]) {
        expect(report, contains(value));
      }
      final private = diagnosticReport(
        operation: 'Загрузка',
        anime: {'title': '/private/path'},
        episode: '1',
        player: 'https://test/?token=key',
        dubber: 'Студия',
        reason: 'token=secret&signature=private',
      );
      expect(private, isNot(contains('private')));
      expect(private, isNot(contains('secret')));
    },
  );

  testWidgets(
    'failed episode copies a safe report and a long title fits a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(340, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const channel = SystemChannels.platform;
      String? copied;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'Clipboard.setData')
          copied = call.arguments['text'] as String;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.runAsync(() async {
        final queue = DownloadQueue((_, _) async => null);
        await queue.ready;
        addTearDown(queue.dispose);
        final job =
            DownloadJob(
                {'title': 'Пример длинного названия с несколькими словами'},
                'Kodik',
                'Студия',
                ['1', '2', '3'],
              )
              ..state = 'failed'
              ..progress = const [
                EpisodeProgress('completed'),
                EpisodeProgress(
                  'failed',
                  quality: '720',
                  httpStatus: 403,
                  error: 'https://private.test/?token=secret',
                ),
                EpisodeProgress('cancelled'),
              ];
        queue.jobs.add(job);
        await tester.pumpWidget(
          DownloadScope(queue, child: const MaterialApp(home: DownloadsPage())),
        );
      });
      await tester.pumpAndSettle();
      expect(find.text('1 из 2'), findsOneWidget);
      await tester.tap(find.textContaining('Пример длинного'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 из 2'), findsOneWidget);
      await tester.tap(find.text('Скопировать отчёт'));
      await tester.pump();
      expect(copied, contains('720'));
      expect(copied, contains('403'));
      expect(copied, isNot(contains('secret')));
      expect(tester.takeException(), isNull);
    },
  );

  Future<DownloadQueue> screen(
    WidgetTester tester, {
    bool selection = false,
  }) async {
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    tester.view.physicalSize = const Size(360, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final queue = DownloadQueue((_, _) async => null);
    addTearDown(queue.dispose);
    await queue.ready;
    queue.saved['video'] = {
      ...anime,
      'path': 'video',
      'player': 'Kodik',
      'dubber': 'Студия',
      'episode': '1',
      'size': 1024,
    };
    if (selection) queue.jobs.add(DownloadJob(anime, 'Kodik', 'Студия', ['2']));
    await tester.pumpWidget(
      DownloadScope(
        queue,
        child: MaterialApp(
          home: DownloadsPage(
            selection: selection
                ? (
                    anime: anime,
                    player: 'Kodik',
                    dubber: 'Студия',
                    episodes: ['1', '2', '3', '4'],
                  )
                : null,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return queue;
  }

  testWidgets('range skips saved and queued episodes', (tester) async {
    await screen(tester, selection: true);
    expect(find.text('Скачана'), findsOneWidget);
    expect(find.text('В очереди'), findsOneWidget);
    await tester.tap(find.text('Диапазон'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Добавить (2)'));
    await tester.pumpAndSettle();
    expect(find.text('Скачать (2)'), findsOneWidget);
  });

  testWidgets('search saved episodes by voice and mark selected watched', (
    tester,
  ) async {
    final queue = await screen(tester);
    await tester.enterText(find.byType(TextField), 'другая');
    await tester.pumpAndSettle();
    expect(find.text('Пример'), findsNothing);
    await tester.enterText(find.byType(TextField), 'студия');
    await tester.pumpAndSettle();
    for (final label in ['Пример', 'Выбрать серии', 'Выбрать все']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    final mark = find.byTooltip('Отметить просмотренными');
    await tester.ensureVisible(mark);
    await tester.tap(mark);
    await tester.pumpAndSettle();
    expect(queue.saved['video']?['watched'], true);
  });
}
