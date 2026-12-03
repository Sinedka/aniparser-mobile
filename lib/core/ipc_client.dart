import 'dart:convert';
import 'dart:io';

import 'core_api.dart';

class IpcClient {
  const IpcClient(this.endpoint);
  final String endpoint;

  // Upstream replaces a client's previous subscription to the same collection.
  // A socket per request lets two shelves/pages subscribe independently.
  Future<RecordData> request(
    String method, [
    RecordData args = const {},
  ]) async {
    final socket = await Socket.connect(
      InternetAddress(endpoint, type: InternetAddressType.unix),
      0,
      timeout: const Duration(seconds: 5),
    );
    RecordData? cached;
    try {
      socket.writeln(jsonEncode({'id': 1, 'method': method, ...args}));
      await socket.flush();
      final lines = socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(const Duration(seconds: 60));
      await for (final line in lines) {
        final reply = jsonDecode(line) as RecordData;
        if (reply['id'] != 1)
          throw const FormatException('Unexpected IPC reply ID');
        if (reply['ok'] != true) {
          if (cached != null) return cached;
          throw StateError(reply['error']?.toString() ?? 'Ошибка ядра');
        }
        if (reply['refreshing'] != true) return reply;
        // An initial empty search/feed is also sent on a cold cache miss.
        if (reply['anime'] != null ||
            (reply['results'] as List?)?.isNotEmpty == true ||
            (reply['feed']?['schedule'] as List?)?.isNotEmpty == true ||
            (reply['items'] as List?)?.isNotEmpty == true) {
          cached = reply;
        }
      }
      throw const SocketException('Ядро закрыло IPC-соединение');
    } finally {
      // Upstream releases all subscriptions belonging to a disconnected client.
      socket.destroy();
    }
  }

  Future<dynamic> call(String method, RecordData args) async {
    final animeId = {'anime_id': args['id']};
    switch (method) {
      case 'hello':
        return request('hello');
      case 'feed':
        return (await request('subscribeFeed'))['feed']['schedule'];
      case 'search':
        return (await request('subscribeSearch', {
          'params': {
            'offset': args['offset'] ?? 0,
            'limit': 50,
            if (args.containsKey('query')) 'q': args['query'],
            if (args.containsKey('status')) 'status': [args['status']],
            if (args.containsKey('sort')) ...{
              'sort': args['sort'],
              'sort_forward': args['sort'] == 'title',
            },
            if (args.containsKey('min_rating'))
              'min_rating': args['min_rating'],
          },
        }))['results'];
      case 'details':
        final detail = (await request('subscribeAnime', animeId))['anime'];
        if (detail == null) throw StateError('Карточка недоступна');
        final local = await Future.wait([
          request('isFavorite', animeId),
          request('getStatus', animeId),
          request('getAnimeSaveData', animeId),
        ]);
        return {
          ...detail as RecordData,
          'favorite': local[0]['value'],
          'status': local[1]['status'],
          'save_data': local[2]['save_data'],
        };
      case 'collection':
      case 'change':
        const names = {
          'history': 'History',
          'favorites': 'Favorites',
          'planned': 'Planned',
          'watching': 'Watched',
          'completed': 'Completed',
          'dropped': 'Dropped',
        };
        final name = names[args['collection']];
        if (name == null)
          throw ArgumentError.value(args['collection'], 'collection');
        if (method == 'collection') {
          return (await request('subscribe$name', {
            'offset': args['offset'] ?? 0,
            'limit': 50,
          }))['items'];
        }
        final add = args['add'] == true;
        final suffix = name == 'Favorites' ? 'Favorite' : name;
        return (await request('${add ? 'add' : 'remove'}$suffix', animeId))[add
            ? 'added'
            : 'removed'];
      case 'progress':
        return (await request('updateAnimeSaveData', {
          ...animeId,
          'player': args['player'],
          'dubber': args['dubber'],
          'episode': args['episode'],
          'time': args['time'],
        }))['save_data'];
      case 'streams':
        return (await request('getVideoOptions', {
          'iframe': args['iframe'],
        }))['qualities'];
      case 'anilibria':
        return request('getAnilibriaVideos', animeId);
      default:
        throw UnsupportedError('Unknown core operation: $method');
    }
  }
}
