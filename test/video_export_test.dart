import 'dart:async';

import 'package:aniparser_mobile/features/downloads/download_queue.dart';
import 'package:aniparser_mobile/features/downloads/downloads_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final mode in ['one', 'selected', 'all', 'cancel', 'partial']) {
    testWidgets('Export saved videos: $mode', (tester) async {
      tester.view.physicalSize = const Size(380, 1050);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      const channel = MethodChannel('aniparser/export');
      final messenger = tester.binding.defaultBinaryMessenger;
      const ipc = MethodChannel('aniparser/ipc');
      messenger.setMockMethodCallHandler(ipc, (_) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(ipc, null));
      final calls = <MethodCall>[];
      final pending = Completer<Map<String, dynamic>>();
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'cancel') {
          pending.complete({'cancelled': true, 'count': 0});
          return null;
        }
        if (mode == 'cancel') return pending.future;
        if (mode == 'partial') return {'count': 1, 'error': 'Нет места'};
        if (mode == 'one') return null;
        return {'count': (call.arguments as List).length};
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final queue = DownloadQueue((_, _) async => null);
      addTearDown(queue.dispose);
      for (final n in ['10', '1', '2']) {
        final path = '/downloads/$n.mp4';
        queue.saved[path] = {
          'path': path,
          'anime_id': 1,
          'title': 'Битва: 1/2',
          'episode': n,
          'player': 'Kodik',
          'dubber': 'Студия',
          'size': 1024,
        };
      }
      await tester.pumpWidget(
        DownloadScope(queue, child: const MaterialApp(home: DownloadsPage())),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Битва: 1/2'));
      await tester.pumpAndSettle();
      if (mode == 'one') {
        await tester.tap(find.byTooltip('Действия с серией 2'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Экспорт в файлы'));
      } else if (mode == 'selected') {
        await tester.tap(find.text('Выбрать серии'));
        await tester.pumpAndSettle();
        for (final n in ['10', '2']) {
          await tester.tap(find.text('Серия $n'));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.text('Экспорт (2)'));
      } else {
        await tester.tap(find.text('Экспорт всех'));
      }
      if (mode == 'cancel') {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await messenger.handlePlatformMessage(
          channel.name,
          channel.codec.encodeMethodCall(
            const MethodCall('progress', [1, 512, 1024]),
          ),
          (_) {},
        );
        await tester.pump();
        expect(find.text('Серия 2 · 2 из 3'), findsOneWidget);
        expect(
          tester
              .widget<LinearProgressIndicator>(
                find.descendant(
                  of: find.byType(AlertDialog),
                  matching: find.byType(LinearProgressIndicator),
                ),
              )
              .value,
          0.5,
        );
        await tester.tap(find.text('Остановить'));
      }
      await tester.pumpAndSettle();
      final files = (calls.first.arguments as List).cast<Map>();
      expect(calls.first.method, 'export');
      expect(files.map((item) => item['path']), [
        if (mode != 'one' && mode != 'selected') '/downloads/1.mp4',
        '/downloads/2.mp4',
        if (mode != 'one') '/downloads/10.mp4',
      ]);
      expect(files.first['name'], contains('Битва 1 2 - Серия '));
      expect(files.first['name'], endsWith('Kodik - Студия.mp4'));
      expect(queue.saved, hasLength(3));
      expect(find.byType(AlertDialog), findsNothing);
      if (mode == 'cancel')
        expect(find.textContaining('Экспорт остановлен'), findsOneWidget);
      if (mode == 'partial')
        expect(
          find.textContaining('Нет места · Сохранено 1 из 3'),
          findsOneWidget,
        );
      if (mode == 'one') expect(find.byType(SnackBar), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
