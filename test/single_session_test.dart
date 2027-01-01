import 'dart:convert';

import 'package:aniparser_mobile/core/ipc_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late IpcClient client;
  late List<Map<String, dynamic>> sent;
  setUp(() {
    sent = [];
    client = IpcClient.embedded((line) async {
      sent.add(jsonDecode(line) as Map<String, dynamic>);
    });
  });
  void reply(int index, Map<String, dynamic> data) {
    client.receive(jsonEncode({'id': sent[index]['id'], 'ok': true, ...data}));
  }

  test('breaking a shared transport fails pending calls once and allows one replacement subscription', () async {
    final errors = <Object>[];
    final old = client.watchAccount().listen((_) {}, onError: errors.add);
    final request = expectLater(
      client.request('getAccount'),
      throwsA(anything),
    );
    client.disconnected();
    client.disconnected();
    await request;
    await old.cancel();
    expect(errors, hasLength(1));
    final events = <Object>[];
    final next = client.watchAccount().listen(events.add);
    final current = client.request('getAccount');
    reply(0, {
      'account': {'generation': 1},
    });
    reply(2, {
      'account': {'generation': 2},
    });
    reply(3, {
      'account': {'generation': 2},
    });
    expect((await current)['account']['generation'], 2);
    expect(events, [
      {'generation': 2},
    ]);
    await next.cancel();
  });

  test('sync, cached and out-of-order replies share one session', () async {
    final events = <Object>[];
    final subscription = client.watchAccount().listen(events.add);
    final cached = <Object>[];
    final first = client.request('subscribeSearch', {
      'query': 'a',
    }, (frame) async => cached.add(frame['results']));
    final second = client.request('subscribeSearch', {'query': 'b'});
    reply(1, {
      'refreshing': true,
      'results': [1],
    });
    reply(2, {
      'results': [2],
    });
    reply(0, {
      'account': {'active': true},
    });
    reply(1, {
      'results': [3],
    });
    expect((await second)['results'], [2]);
    expect((await first)['results'], [3]);
    expect(cached, [
      [1],
    ]);
    expect(events, [
      {'active': true},
    ]);
    await subscription.cancel();
    expect(sent.last['method'], 'unsubscribeSync');
    expect(sent.last['target_id'], sent.first['id']);
  });

  test('successive pages release the old subscription before reuse', () async {
    final first = client.request('subscribeHistory');
    final second = client.request('subscribeHistory', {'offset': 20});
    expect(sent, hasLength(1));
    reply(0, {
      'items': [1],
    });
    await first;
    await Future<void>.delayed(Duration.zero);
    expect(sent.map((f) => f['method']), [
      'subscribeHistory',
      'unsubscribeHistory',
      'subscribeHistory',
    ]);
    expect(sent[1]['target_id'], sent[0]['id']);
    reply(2, {
      'items': [2],
    });
    expect((await second)['items'], [2]);
    expect(sent.last['target_id'], sent[2]['id']);
  });
}
