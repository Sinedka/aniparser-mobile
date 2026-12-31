import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../diagnostics/journal.dart';
import 'core_api.dart';
import 'failure_message.dart';

class IpcClient {
  const IpcClient(this.endpoint);
  final String endpoint;
  static int _requestId = 0;

  // Upstream replaces a client's previous subscription to the same collection.
  // A socket per request lets two shelves/pages subscribe independently.
  Future<RecordData> request(
    String method, [
    RecordData args = const {},
    Future<void> Function(RecordData)? onCached,
  ]) async {
    final tag = 'IPC #${++_requestId} · $method';
    final timer = Stopwatch()..start();
    void log(String result, {LogLevel level = LogLevel.info}) {
      appJournal.add(
        '$tag · $result · ${timer.elapsedMilliseconds} мс',
        level: level,
      );
    }

    appJournal.add('$tag · запрос');
    Socket? socket;
    RecordData? cached;
    try {
      socket = await Socket.connect(
        InternetAddress(endpoint, type: InternetAddressType.unix),
        0,
        timeout: const Duration(seconds: 5),
      );
      socket.writeln(jsonEncode({'id': 1, 'method': method, ...args}));
      await socket.flush().timeout(const Duration(seconds: 5));
      final lines = socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(const Duration(seconds: 60));
      await for (final line in lines) {
        final reply = jsonDecode(line);
        if (reply is! RecordData || reply['ok'] is! bool) {
          throw const FormatException('Invalid IPC response');
        }
        if (reply['id'] != 1)
          throw const FormatException('Unexpected IPC reply ID');
        if (reply['ok'] != true) {
          final status = reply['status'];
          final result = status is int ? 'Отказ ядра ($status)' : 'Отказ ядра';
          if (cached != null) {
            log('$result, использован кэш', level: LogLevel.warning);
            return cached;
          }
          log(result, level: LogLevel.error);
          throw CoreFailure(
            reply['error']?.toString() ?? 'Ошибка ядра',
            (reply['status'] as num?)?.toInt(),
          );
        }
        if (reply['refreshing'] != true) {
          log('ответ');
          return reply;
        }
        // An initial empty search/feed is also sent on a cold cache miss.
        if (reply['anime'] != null ||
            (reply['results'] as List?)?.isNotEmpty == true ||
            reply['next_offset'] != null ||
            (reply['feed']?['schedule'] as List?)?.isNotEmpty == true ||
            (reply['items'] as List?)?.isNotEmpty == true) {
          if (cached == null) log('получен кэш, ожидается обновление');
          cached = reply;
          await onCached?.call(reply);
        } else {
          log('ожидается обновление');
        }
      }
      throw const SocketException('Ядро закрыло IPC-соединение');
    } on IOException catch (error) {
      final result = 'Ошибка ввода-вывода (${error.runtimeType})';
      if (cached != null) {
        log('$result, использован кэш', level: LogLevel.warning);
        return cached;
      }
      log(result, level: LogLevel.error);
      if (error is SocketException)
        throw CoreFailure('IPC: ${error.message}', null);
      rethrow;
    } on TimeoutException {
      if (cached != null) {
        log('Тайм-аут, использован кэш', level: LogLevel.warning);
        return cached;
      }
      log('Тайм-аут', level: LogLevel.error);
      rethrow;
    } on FormatException {
      log('Неверный формат ответа', level: LogLevel.error);
      if (cached != null) return cached;
      rethrow;
    } finally {
      // Upstream releases all subscriptions belonging to a disconnected client.
      socket?.destroy();
    }
  }

  Future<dynamic> call(
    String method,
    RecordData args, {
    CachedResult? onCached,
  }) async {
    Future<dynamic> load(
      String command,
      RecordData params,
      dynamic Function(RecordData) select,
    ) async => select(
      await request(
        command,
        params,
        onCached == null ? null : (reply) async => onCached(select(reply)),
      ),
    );
    final animeId = {'anime_id': args['id']};
    switch (method) {
      case 'friends':
      case 'getAuthProviders':
      case 'beginOAuth':
      case 'finishOAuth':
      case 'updateProfile':
      case 'register':
      case 'login':
      case 'logout':
      case 'deleteAccount':
      case 'syncNow':
      case 'getAccount':
      case 'revokeDevice':
      case 'requestPasswordReset':
      case 'requestVerification':
        return (await request(method, args))['account'];
      case 'hello':
        return request('hello');
      case 'appSettings':
        return request('getAppSettings');
      case 'updateAppSettings':
        return request('updateAppSettings', args);
      case 'feed':
        return load('subscribeFeed', {}, (reply) => reply['feed']['schedule']);
      case 'genres':
        return (await request('getGenres'))['genres'];
      case 'search':
      case 'searchPage':
        return load('subscribeSearch', {
          'params': {
            'offset': args['offset'] ?? 0,
            'limit': 50,
            if (args['query'] case final String query when query.isNotEmpty)
              'q': query,
            if (args['status'] case final String status) 'status': [status],
            if (args['status'] case final List<String> statuses)
              'status': statuses,
            if (args.containsKey('sort')) ...{
              'sort': args['sort'],
              'sort_forward': args['sort_forward'] ?? (args['sort'] == 'title'),
            },
            for (final filter in [
              'types',
              'season',
              'genres',
              'studio_ids',
              'min_rating',
              'max_rating',
              'to_year',
              'exclude_collections',
            ])
              if (args.containsKey(filter)) filter: args[filter],
          },
        }, (reply) => method == 'searchPage' ? reply : reply['results']);
      case 'details':
        late final local = Future.wait([
          request('isFavorite', animeId),
          request('getStatus', animeId),
          request('getAnimeSaveData', animeId),
        ]);
        Future<RecordData> details(RecordData reply) async {
          final detail = reply['anime'] as RecordData?;
          if (detail == null) throw StateError('Карточка недоступна');
          if (detail.containsKey('favorite')) return detail;
          // Earlier standalone v3 servers ignore include_user_state.
          final values = await local;
          return {
            ...detail,
            'favorite': values[0]['value'],
            'status': values[1]['status'],
            'save_data': values[2]['save_data'],
          };
        }
        return details(
          await request(
            'subscribeAnime',
            {...animeId, 'include_user_state': true},
            onCached == null
                ? null
                : (reply) async => onCached(await details(reply)),
          ),
        );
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
          return load('subscribe$name', {
            'offset': args['offset'] ?? 0,
            'limit': 50,
          }, (reply) => reply['items']);
        }
        final add = args['add'] == true;
        final suffix = name == 'Favorites' ? 'Favorite' : name;
        return (await request('${add ? 'add' : 'remove'}$suffix', animeId))[add
            ? 'added'
            : 'removed'];
      case 'savedProgress':
        return (await request('getAnimeSaveData', animeId))['save_data'];
      case 'progress':
        return (await request('updateAnimeSaveData', {
          ...animeId,
          'player': args['player'],
          'dubber': args['dubber'],
          'episode': args['episode'],
          'time': args['time'],
          if (args['flush'] == true) 'flush': true,
        }))['save_data'];
      case 'streams':
        return (await request('getVideoOptions', {
          'iframe': args['iframe'],
        }))['qualities'];
      case 'listDownloads':
        return (await request(method))['files'];
      case 'downloadVideos':
        return (await request(method, {
          ...animeId,
          'player': args['player'],
          'dubber': args['dubber'],
          'episodes': args['episodes'],
          if (args['sequential'] == true) 'sequential': true,
        }))['job_id'];
      case 'removeDownload':
        return request(method, {...animeId, 'path': args['path']});
      case 'interruptDownload':
      case 'getDownloadStatus':
        return request(method, {'job_id': args['job_id']});
      default:
        throw UnsupportedError('Unknown core operation: $method');
    }
  }
}
