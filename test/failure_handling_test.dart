import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:aniparser_mobile/core/failure_message.dart';
import 'package:aniparser_mobile/features/downloads/download_queue.dart';
import 'package:aniparser_mobile/features/downloads/downloads_page.dart';
import 'package:aniparser_mobile/shared/widgets/query_view.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const ipc = MethodChannel('aniparser/ipc');

  test('errors hide credentials and paths and explain recovery', () {
    const secret = 'https://private.example/?token=secret';
    for (final (error, hint) in <(Object, String)>[
      (const CoreFailure(secret, 429), 'запросов'),
      (const CoreFailure(secret, 503), 'Сервер'),
      (
        PlatformException(code: 'VideoError', message: 'HTTP 403 $secret'),
        'Источник',
      ),
      (TimeoutException(secret), 'ожидания'),
      (const SocketException(secret), 'интернет'),
      (
        const FileSystemException(
          'write failed',
          '/secret',
          OSError('disk', 28),
        ),
        'места',
      ),
      (
        const FileSystemException('read failed', '/secret', OSError('file', 2)),
        'Файл',
      ),
      (StateError('bad response $secret'), 'Повторите попытку'),
    ]) {
      final result = failureMessage(error, 'Повторите попытку');
      expect(result, contains(hint));
      expect(result, isNot(contains('secret')));
    }
  });

  testWidgets('a malformed catalog response can be reloaded', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: QueryView(
            (_) async => ++attempts == 1 ? 17 : 'Каталог',
            (data) => Text(data as String),
            loading: const Text('Ждите'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Повторить'), findsOneWidget);
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();
    expect(find.text('Каталог'), findsOneWidget);
    expect(attempts, 2);
  });

  testWidgets(
    'failed episodes show their own cause without exposing media URLs',
    (tester) async {
      final queue = DownloadQueue((_, _) async => null);
      addTearDown(queue.dispose);
      final job =
          DownloadJob({'title': 'Пример'}, 'Kodik', 'Озвучка', ['1', '2'])
            ..state = 'failed'
            ..error = 'https://secret.example'
            ..httpStatus = 403
            ..progress = const [
              EpisodeProgress(
                'failed',
                error: 'No space left on device',
                httpStatus: 0,
              ),
              EpisodeProgress(
                'failed',
                error: 'https://secret.example',
                httpStatus: 429,
              ),
            ];
      queue.jobs.add(job);
      await tester.pumpWidget(
        DownloadScope(queue, child: const MaterialApp(home: DownloadsPage())),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Источник'), findsOneWidget);
      expect(find.textContaining('secret'), findsNothing);
      await tester.tap(find.textContaining('Пример'));
      await tester.pumpAndSettle();
      expect(find.textContaining('места'), findsOneWidget);
      expect(find.textContaining('запросов'), findsOneWidget);
      expect(find.textContaining('secret'), findsNothing);
    },
  );

  test(
    'a corrupt index and a broken job do not hide completed downloads',
    () async {
      final root = await Directory.systemTemp.createTemp('index-recovery-');
      final index = await File('${root.path}/downloads.json')
          .writeAsString('[broken');
      final directory = await Directory('${root.path}/download-queue').create();
      final video = await File('${root.path}/episode.mp4').create();
      await File('${directory.path}/1.json').writeAsString('{');
      final journal = File('${directory.path}/2.json');
      await journal.writeAsString(
        jsonEncode({
          'anime': {'anime_id': 9, 'title': 'Пример'},
          'player': 'Kodik',
          'dubber': 'Озвучка',
          'episodes': ['1', '2'],
          'files': [video.path, null],
          'state': 'failed',
          'status': 503,
          'episode_errors': {
            '1': {'state': 'failed', 'status': 429, 'error': 'private'},
          },
        }),
      );
      binding.defaultBinaryMessenger.setMockMethodCallHandler(ipc, (
        call,
      ) async {
        expect(call.method, 'downloadIndex');
        return index.path;
      });
      addTearDown(() async {
        binding.defaultBinaryMessenger.setMockMethodCallHandler(ipc, null);
        await root.delete(recursive: true);
      });
      final queue = DownloadQueue((_, _) async => null, background: true);
      addTearDown(queue.dispose);
      await queue.ready;
      expect(queue.storageError, isNotNull);
      expect(queue.jobs.single.httpStatus, 503);
      expect(queue.jobs.single.progress.last.httpStatus, 429);
      expect(queue.jobs.single.progress.first.state, 'completed');
      expect(queue.forAnime(9).single['episode'], '1');
      expect(jsonDecode(await index.readAsString()), hasLength(1));
      expect(
        await root.list().any((file) => file.path.endsWith('.bak')),
        isTrue,
      );
    },
  );

  test(
    'a missing file in a completed receipt can be downloaded again',
    () async {
      final root = await Directory.systemTemp.createTemp('queue-stopped-');
      final directory = await Directory('${root.path}/download-queue').create();
      final item = File('${directory.path}/1.json');
      final video = await File('${root.path}/saved.mp4').create();
      await item.writeAsString(
        jsonEncode({
          'anime': {'anime_id': 7, 'title': 'Пример'},
          'player': 'Kodik',
          'dubber': 'Озвучка',
          'episodes': ['1', '2'],
          'files': [video.path, '${root.path}/missing.mp4'],
          'state': 'completed',
        }),
      );
      binding.defaultBinaryMessenger.setMockMethodCallHandler(ipc, (
        call,
      ) async {
        expect(call.method, 'downloadIndex');
        return '${root.path}/index.json';
      });
      addTearDown(() async {
        binding.defaultBinaryMessenger.setMockMethodCallHandler(ipc, null);
        await root.delete(recursive: true);
      });
      final queue = DownloadQueue((_, _) async => null, background: true);
      addTearDown(queue.dispose);
      await queue.ready;
      expect(queue.jobs.single.active, isFalse);
      expect(queue.jobs.single.remaining, 1);
      expect(queue.jobs.single.error, 'File not found');
      expect(queue.jobs.single.progress.first.state, 'completed');
      expect(queue.jobs.single.progress.last.state, 'failed');
      expect(queue.saved.values.single['episode'], '1');
    },
  );

  test(
    'interrupted service keeps successful series and offers resume',
    () async {
      final root = await Directory.systemTemp.createTemp('queue-stopped-');
      final directory = await Directory('${root.path}/download-queue').create();
      final item = File('${directory.path}/1.json');
      final video = await File('${root.path}/saved.mp4').create();
      await item.writeAsString(
        jsonEncode({
          'anime': {'anime_id': 7, 'title': 'Пример'},
          'player': 'Kodik',
          'dubber': 'Озвучка',
          'episodes': ['1', '2'],
          'files': [video.path, null],
          'state': 'running',
        }),
      );
      await File('${item.path}.interrupted').create();
      binding.defaultBinaryMessenger.setMockMethodCallHandler(ipc, (
        call,
      ) async {
        expect(call.method, 'downloadIndex');
        return '${root.path}/index.json';
      });
      addTearDown(() async {
        binding.defaultBinaryMessenger.setMockMethodCallHandler(ipc, null);
        await root.delete(recursive: true);
      });
      final queue = DownloadQueue((_, _) async => null, background: true);
      addTearDown(queue.dispose);
      await queue.ready;
      expect(queue.jobs.single.active, isFalse);
      expect(queue.jobs.single.progress.first.state, 'completed');
      expect(queue.jobs.single.progress.last.state, 'failed');
      expect(queue.saved.values.single['episode'], '1');
    },
  );
}
