import 'package:aniparser_mobile/app/app.dart';
import 'package:aniparser_mobile/app/offline_mode.dart';
import 'package:aniparser_mobile/features/downloads/download_queue.dart';
import 'package:aniparser_mobile/features/downloads/downloads_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const ipc = MethodChannel('aniparser/ipc');
  const network = MethodChannel('aniparser/offline');
  setUp(() => messenger.setMockMethodCallHandler(ipc, (_) async => null));
  tearDown(() {
    messenger.setMockMethodCallHandler(ipc, null);
    messenger.setMockMethodCallHandler(network, null);
  });
  testWidgets('Drawer pins a local-only library and badge restores catalog', (
    t,
  ) async {
    await t.pumpWidget(
      AniParser(
        core: (method, args) async => [
          {'anime_id': 3, 'title': 'Онлайн'},
        ],
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.menu));
    await t.pumpAndSettle();
    await t.tap(find.text('Офлайн-режим'));
    await t.pumpAndSettle();
    expect(find.text('Офлайн'), findsOneWidget);
    expect(find.text('Скачанных серий пока нет'), findsOneWidget);
    expect(find.text('Онгоинги'), findsNothing);
    await t.tap(find.text('Офлайн'));
    await t.pumpAndSettle();
    await t.tap(
      find.widgetWithText(CheckedPopupMenuItem<bool>, 'Автоматически'),
    );
    await t.pumpAndSettle();
    expect(find.text('Онгоинги'), findsOneWidget);
    expect(find.text('Офлайн'), findsNothing);
  });
  testWidgets('Manual mode survives a connected cold start on a narrow phone', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    messenger.setMockMethodCallHandler(
      network,
      (call) async => {'online': true, 'manual': true},
    );
    final mode = OfflineMode(monitor: true);
    final queue = DownloadQueue((_, _) async => null);
    addTearDown(queue.dispose);
    addTearDown(mode.dispose);
    await t.pumpWidget(
      OfflineScope(
        mode,
        child: DownloadScope(
          queue,
          child: const MaterialApp(home: OfflineGate(child: Text('Каталог'))),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Офлайн'), findsOneWidget);
    expect(find.text('Каталог'), findsNothing);
    expect(find.text('Открыть каталог').hitTestable(), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('Offline startup, cached-only search and reconnect', (t) async {
    var manual = false;
    var online = false;
    messenger.setMockMethodCallHandler(network, (call) async {
      if (call.method == 'manual') manual = call.arguments == true;
      return call.method == 'status'
          ? {'manual': manual, 'online': online}
          : null;
    });
    final mode = OfflineMode(monitor: true);
    final calls = <String>[];
    final queue = DownloadQueue((method, args) async {
      calls.add(method);
      return [];
    });
    addTearDown(queue.dispose);
    addTearDown(mode.dispose);
    for (final id in [1, 2, 3]) {
      queue.saved['/$id.mp4'] = {
        'anime_id': id,
        'title': 'Аниме $id',
        'path': '/$id.mp4',
        'player': 'Kodik',
        'dubber': 'Студия',
        'episode': '1',
        'size': id == 3 ? 0 : 1000,
        'poster': {'big': 'https://example.test/cover.jpg'},
      };
    }
    queue.jobs.add(
      DownloadJob(
        {'anime_id': 4, 'title': 'Не скачано'},
        'Kodik',
        'Студия',
        ['1'],
      ),
    );
    await t.pumpWidget(
      OfflineScope(
        mode,
        child: DownloadScope(
          queue,
          child: const MaterialApp(home: OfflineGate(child: Text('Каталог'))),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Аниме 1'), findsOneWidget);
    expect(find.text('Аниме 2'), findsOneWidget);
    expect(find.text('Аниме 3'), findsNothing);
    expect(find.text('Не скачано'), findsNothing);
    expect(find.byType(Image), findsNothing);
    await t.enterText(find.byType(TextField), 'аниме 2');
    await t.pumpAndSettle();
    expect(find.text('Аниме 1'), findsNothing);
    await t.tap(find.text('Аниме 2'));
    await t.pumpAndSettle();
    expect(find.text('Серия 1'), findsOneWidget);
    expect(find.text('Экспорт'), findsOneWidget);
    expect(calls, isEmpty);
    Future<void> connect(bool state) async {
      online = state;
      await messenger.handlePlatformMessage(
        network.name,
        network.codec.encodeMethodCall(MethodCall('connection', state)),
        (_) {},
      );
      await t.pumpAndSettle();
    }

    await connect(true);
    expect(find.text('Каталог'), findsOneWidget);
    await connect(false);
    expect(find.text('Офлайн'), findsOneWidget);
    await mode.setManual(true);
    await connect(true);
    expect(manual, isTrue);
    expect(find.text('Офлайн'), findsOneWidget);
    await mode.setManual(false);
    await t.pumpAndSettle();
    expect(find.text('Каталог'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
}
