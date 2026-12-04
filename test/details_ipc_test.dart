import 'dart:convert';
import 'dart:io';

import 'package:aniparser_mobile/core/ipc_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cached and refreshed details use one IPC subscription', () async {
    final dir = await Directory.systemTemp.createTemp('details-ipc-');
    addTearDown(() => dir.delete(recursive: true));
    final endpoint = '${dir.path}/core.sock';
    final server = await ServerSocket.bind(
      InternetAddress(endpoint, type: InternetAddressType.unix),
      0,
    );
    addTearDown(server.close);
    final requests = <Map<String, dynamic>>[];
    final card = {
      'anime_id': 7,
      'favorite': true,
      'status': 2,
      'save_data': {'episode': '3'},
    };
    server.listen((socket) async {
      final line = await socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first;
      final request = jsonDecode(line) as Map<String, dynamic>;
      requests.add(request);
      final reply = {'id': request['id'], 'ok': true};
      if (request['method'] == 'subscribeAnime') {
        socket.writeln(
          jsonEncode({...reply, 'anime': card, 'refreshing': true}),
        );
        socket.writeln(
          jsonEncode({
            ...reply,
            'event': 'anime.updated',
            'anime': {...card, 'title': 'Updated'},
          }),
        );
      } else {
        socket.writeln(
          jsonEncode({...reply, 'ok': false, 'error': 'Unexpected request'}),
        );
      }
      await socket.close();
    });

    final cached = <dynamic>[];
    final details = await IpcClient(endpoint)
        .call('details', {'id': 7}, onCached: cached.add);
    expect(cached, [card]);
    expect(details, {...card, 'title': 'Updated'});
    expect(requests, [
      {
        'id': 1,
        'method': 'subscribeAnime',
        'anime_id': 7,
        'include_user_state': true,
      },
    ]);
  }, skip: Platform.isWindows);
}
