import 'test_core_server.dart';

Future<void> main(List<String> args) async {
  var server = await TestCoreServer.start();
  try {
    var callCore = server.client.call;
    await callCore('change', {'id': 1, 'collection': 'history', 'add': true});
    await callCore('progress', {
      'id': 1,
      'player': 'smoke',
      'dubber': 'smoke',
      'episode': '1',
      'time': 42,
    });
    await callCore('change', {'id': 1, 'collection': 'history', 'add': false});
    for (final collection in ['favorites', 'planned', 'watching']) {
      await callCore('change', {
        'id': 1,
        'collection': collection,
        'add': true,
      });
    }
    final data = server.directory;
    await server.stop(removeData: false);
    server = await TestCoreServer.start(data: data);
    callCore = server.client.call;
    final api = server.client;
    if ((await api.request('getAnimeSaveData', {
              'anime_id': 1,
            }))['save_data']['time'] !=
            42 ||
        (await api.request('getStatus', {'anime_id': 1}))['status'] != 2 ||
        (await api.request('isFavorite', {'anime_id': 1}))['value'] != true ||
        (await callCore('collection', {
          'collection': 'history',
        }) as List).isNotEmpty) {
      throw StateError('IPC state did not survive service restart');
    }
    print('IPC v3, history, favorites, status and durable progress passed');
    if (!args.contains('--live')) return;
    final pages = await Future.wait([
      for (final offset in [0, 50])
        callCore('search', {
          'status': 'ongoing',
          'sort': 'views',
          'offset': offset,
        }),
    ]);
    final first = (pages.first as List).map((row) => row['anime_id']).toSet();
    if (first.isEmpty ||
        (first.length == 50 &&
            (pages.last as List).isNotEmpty &&
            (pages.last as List).every(
              (row) => first.contains(row['anime_id']),
            ))) {
      throw StateError('IPC search pagination returned no distinct results');
    }
    final collections = await Future.wait([
      for (final group in ['favorites', 'watching', 'planned'])
        callCore('collection', {'collection': group, 'offset': 0}),
    ]);
    if (collections[0].single['anime_id'] != 1 ||
        collections[1].single['anime_id'] != 1 ||
        collections[2].isNotEmpty) {
      throw StateError(
        'IPC collection snapshots did not match persisted state',
      );
    }
    final feed = await callCore('feed', {}) as List;
    print('Schedule: ${feed.length}');
    for (final item in feed.take(6)) {
      final id = item['anime_id'];
      final search = await callCore('search', {'query': item['title']}) as List;
      if (search.isEmpty) continue;
      final detail = await callCore('details', {'id': id});
      for (final player in detail['players']) {
        try {
          final ep = player['dubbers'].first['episodes'].first;
          final options =
              await callCore('streams', {'iframe': ep['iframe_url']}) as List;
          if (options.any(
            (s) => Uri.tryParse(s['url'])?.hasAuthority == true,
          )) {
            print(
              'Real episode resolved through ${player['name']}, ${options.length} qualities',
            );
            return;
          }
        } catch (_) {
          continue;
        }
      }
    }
    throw StateError('No playable streams resolved');
  } finally {
    await server.stop();
  }
}
