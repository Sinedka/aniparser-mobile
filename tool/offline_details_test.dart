// Linux host integration test with the real upstream IPC process and live catalog.
import 'dart:io';

import 'package:aniparser_mobile/app/app.dart';
import 'package:aniparser_mobile/shared/widgets/anime_cover.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_core_server.dart';

// Only this test process can reach the loopback proxy. It tunnels TLS to the
// catalog; closing it also interrupts keep-alive connections in the child core.
class CatalogConnection {
  CatalogConnection(this.listener);
  final HttpServer listener;
  final sockets = <Socket>{};
  bool offline = false;

  static Future<CatalogConnection> start() async {
    final proxy = CatalogConnection(
      await HttpServer.bind(InternetAddress.loopbackIPv4, 0),
    );
    proxy.listener.listen(proxy.connect);
    return proxy;
  }

  Future<void> connect(HttpRequest request) async {
    if (request.method != 'CONNECT' ||
        request.uri.toString() != 'api.yani.tv:443') {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }
    final client = await request.response.detachSocket(writeHeaders: false);
    Socket? remote;
    try {
      final upstream = await Socket.connect(
        'api.yani.tv',
        443,
        timeout: const Duration(seconds: 10),
      );
      remote = upstream;
      if (offline) return;
      sockets.addAll([client, upstream]);
      client.write('HTTP/1.1 200 Connection established\r\n\r\n');
      await client.flush();
      await Future.wait([
        upstream.addStream(client),
        client.addStream(upstream),
      ], eagerError: true);
    } on IOException {
      // The offline step deliberately interrupts the TLS tunnel.
    } finally {
      client.destroy();
      remote?.destroy();
      sockets.removeAll([client, if (remote != null) remote]);
    }
  }

  Future<void> disconnect() async {
    offline = true;
    for (final socket in sockets.toList()) {
      socket.destroy();
    }
    await listener.close(force: true);
  }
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
      final proxy = (await t.runAsync(CatalogConnection.start))!;
      addTearDown(proxy.disconnect);
      final backend = (await t.runAsync(
        () => TestCoreServer.start(
          environment: {
            'https_proxy': 'http://127.0.0.1:${proxy.listener.port}',
            'no_proxy': '',
            'NO_PROXY': '',
          },
        ),
      ))!;
      addTearDown(backend.stop);
      await t.pumpWidget(AniParser(core: backend.client.call));
      final covers = find.byType(AnimeCover);
      await waitFor(t, covers);
      final title = t.widget<AnimeCover>(covers.first).item['title'] as String;
      await t.tap(covers.first);
      await waitFor(t, find.text('Смотреть'));
      expect(find.text(title), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();

      await t.runAsync(proxy.disconnect);
      await t.tap(covers.first);
      await waitFor(t, find.text('Смотреть'));
      expect(find.text(title), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();

      // Search can prime partial cards. Use a fresh query as the cold control.
      await t.runAsync(() async {
        await expectLater(
          backend.client.call('search', {'query': 'offline-ipc-control'}),
          throwsStateError,
        );
      });
    },
  );
}
