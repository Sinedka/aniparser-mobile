import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../diagnostics/journal.dart';
import 'core_api.dart';
import 'failure_message.dart';

class IpcClient {
  IpcClient(this.endpoint) : _writeFrame = null, _requestId = 0;
  IpcClient.embedded(this._writeFrame)
    : endpoint = '',
      _requestId = DateTime.now().microsecondsSinceEpoch;

  final String endpoint;
  final Future<void> Function(String)? _writeFrame;
  int _requestId;
  Socket? _socket;
  Future<Socket>? _connecting;
  final _pending = <int, StreamController<RecordData>>{};
  final _collections = <String, Future<void>>{};
  static const _pages = {
    'subscribeHistory',
    'subscribeFavorites',
    'subscribePlanned',
    'subscribeWatched',
    'subscribeCompleted',
    'subscribeDropped',
  };

  void receive(String line) {
    final reply = jsonDecode(line);
    if (reply is! RecordData || reply['id'] is! int || reply['ok'] is! bool) {
      throw const FormatException('Invalid IPC response');
    }
    _pending[reply['id']]?.add(reply);
  }

  void disconnected([Object? cause]) {
    final old = _socket;
    _socket = null;
    old?.destroy();
    final pending = _pending.values.toList();
    _pending.clear();
    for (final stream in pending) {
      stream.addError(
        cause ?? const SocketException('Ядро закрыло IPC-соединение'),
      );
      unawaited(stream.close());
    }
  }

  Future<Socket> _connect() async {
    try {
      final socket = await Socket.connect(
        InternetAddress(endpoint, type: InternetAddressType.unix),
        0,
        timeout: const Duration(seconds: 5),
      );
      _socket = socket;
      void fail([Object? error]) {
        if (identical(_socket, socket)) disconnected(error);
      }

      socket
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(
            (line) {
              if (!identical(_socket, socket)) return;
              try {
                receive(line);
              } catch (e) {
                fail(e);
              }
            },
            onDone: fail,
            onError: fail,
            cancelOnError: true,
          );
      return socket;
    } finally {
      _connecting = null;
    }
  }

  Future<void> _send(RecordData frame) async {
    final line = jsonEncode(frame);
    final write = _writeFrame;
    if (write != null) return write(line);
    final socket = _socket ?? await (_connecting ??= _connect());
    socket.writeln(line);
  }

  Stream<RecordData> _frames(String method, RecordData args) {
    final id = ++_requestId;
    late StreamController<RecordData> stream;
    var terminal = false;
    stream = StreamController<RecordData>(
      onListen: () {
        _pending[id] = stream;
        _send({...args, 'id': id, 'method': method}).catchError((Object error) {
          if (_pending.remove(id) != null) {
            stream.addError(error);
            unawaited(stream.close());
          }
        });
      },
      onCancel: () async {
        if (_pending.remove(id) == null || !method.startsWith('subscribe'))
          return;
        if (terminal &&
            !_pages.contains(method) &&
            method != 'subscribeSync' &&
            method != 'subscribeAppSettings')
          return;
        try {
          await _send({
            'id': ++_requestId,
            'method': 'un${method}',
            'target_id': id,
          });
        } catch (_) {
          // A disconnected session releases its subscriptions in Core.
        }
      },
    );
    return stream.stream.map((reply) {
      terminal = reply['refreshing'] != true;
      return reply;
    });
  }

  Stream<RecordData> watchAccount() =>
      _frames('subscribeSync', {}).map((reply) {
        if (reply['ok'] != true || reply['account'] is! RecordData) {
          throw const FormatException('Invalid account event');
        }
        return reply['account'] as RecordData;
      });

  // One collection subscription per kind. Other operations, including sync
  // events and concurrent searches, can interleave on this same connection.
  Future<RecordData> request(
    String method, [
    RecordData args = const {},
    Future<void> Function(RecordData)? onCached,
  ]) async {
    if (!_pages.contains(method)) return _request(method, args, onCached);
    final previous = _collections[method];
    final done = Completer<void>();
    _collections[method] = done.future;
    try {
      if (previous != null) await previous;
      return await _request(method, args, onCached);
    } finally {
      done.complete();
      if (identical(_collections[method], done.future))
        _collections.remove(method);
    }
  }

  Future<RecordData> _request(
    String method,
    RecordData args,
    Future<void> Function(RecordData)? onCached,
  ) async {
    final tag = 'IPC #${_requestId + 1} · $method';
    final timer = Stopwatch()..start();
    void log(String result, {LogLevel level = LogLevel.info}) {
      appJournal.add(
        '$tag · $result · ${timer.elapsedMilliseconds} мс',
        level: level,
      );
    }

    appJournal.add('$tag · запрос');
    RecordData? cached;
    try {
      final frames = _frames(method, args).timeout(const Duration(seconds: 60));
      await for (final reply in frames) {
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
      case 'animeLists':
        return (await request(method, {'selection': args}))['account'];
      case 'friends':
      case 'getAuthProviders':
      case 'beginOAuth':
      case 'finishOAuth':
      case 'getIdentityStatus':
      case 'requestEmailChange':
      case 'beginGoogleLink':
      case 'finishGoogleLink':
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
      case 'getStatuses':
        return (await request(method, args))['statuses'];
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
      case 'setDownloadWatched':
        return request(method, {
          ...animeId,
          'paths': args['paths'],
          'watched': args['watched'],
        });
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
