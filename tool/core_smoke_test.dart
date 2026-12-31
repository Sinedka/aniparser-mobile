import 'package:flutter_test/flutter_test.dart';

import 'core_smoke.dart' as smoke;
import 'test_core_server.dart';

void main() {
  test('two applications own independent Core sessions and settings', () async {
    final a = await TestCoreServer.start();
    addTearDown(a.stop);
    final b = await TestCoreServer.start();
    addTearDown(b.stop);
    final account = a.client.watchAccount().first;
    final hello = await a.client.request('hello');
    expect(hello['max_clients'], 1);
    await account.timeout(const Duration(seconds: 5));
    await a.client.request('updateAppSettings', {
      'settings': {
        'player': {'speed': 1.25},
      },
    });
    final settings = await Future.wait([
      a.client.request('getAppSettings'),
      b.client.request('getAppSettings'),
    ]);
    expect(settings[0]['settings']['player']['speed'], 1.25);
    expect(settings[1]['settings']['player']['speed'], 1.0);
  });

  test(
    'Core retains data across private server restarts',
    () => smoke.main([]),
  );
}
