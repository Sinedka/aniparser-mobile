// Linux host smoke test. Run with the built bridge on LD_LIBRARY_PATH and
// ANIPARSER_DATA_DIR set to a new empty directory. First open uses the live API.
import 'dart:ffi';
import 'dart:io';

import 'package:aniparser_mobile/app/app.dart';
import 'package:aniparser_mobile/shared/widgets/anime_cover.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';

void blockNativeNetwork(int port) {
  final setenv = DynamicLibrary.process()
      .lookupFunction<
        Int32 Function(Pointer<Utf8>, Pointer<Utf8>, Int32),
        int Function(Pointer<Utf8>, Pointer<Utf8>, int)
      >('setenv');
  using((arena) {
    for (final entry in {
      'https_proxy': 'http://127.0.0.1:$port',
      'no_proxy': '',
      'NO_PROXY': '',
    }.entries) {
      expect(
        setenv(
          entry.key.toNativeUtf8(allocator: arena),
          entry.value.toNativeUtf8(allocator: arena),
          1,
        ),
        0,
      );
    }
  });
}

Future<void> waitFor(WidgetTester tester, Finder finder) async {
  final timeout = Stopwatch()..start();
  while (finder.evaluate().isEmpty &&
      timeout.elapsed < const Duration(seconds: 45)) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(finder, findsWidgets);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Open a title, go home, block network and reopen the same title',
    (t) async {
      final path = Platform.environment['ANIPARSER_DATA_DIR'];
      if (path == null || Directory(path).listSync().isNotEmpty) {
        fail('Use a new empty ANIPARSER_DATA_DIR');
      }
      await t.pumpWidget(const AniParser());
      final covers = find.byType(AnimeCover);
      await waitFor(t, covers);
      final title = t.widget<AnimeCover>(covers.first).item['title'] as String;
      await t.tap(covers.first);
      await waitFor(t, find.text('Смотреть'));
      expect(find.text(title), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();

      // Reject connections from libcurl in this test process only.
      final proxy = await t.runAsync(() async {
        final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((socket) => socket.destroy());
        return server;
      });
      addTearDown(() => proxy!.close());
      blockNativeNetwork(proxy!.port);
      await t.tap(covers.first);
      await waitFor(t, find.text('Смотреть'));
      expect(find.text(title), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();

      await t.tap(covers.at(1));
      await waitFor(t, find.text('Повторить'));
    },
  );
}
