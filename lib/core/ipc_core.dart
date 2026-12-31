import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../diagnostics/journal.dart';
import 'core_api.dart';
import 'ipc_client.dart';

Future<dynamic> callCore(
  String method,
  RecordData args, {
  CachedResult? onCached,
}) async {
  final timer = Stopwatch()..start();
  final String endpoint;
  try {
    endpoint = await _endpoint();
  } catch (error) {
    appJournal.add(
      'Сервис ядра · $method · ${error.runtimeType} · ${timer.elapsedMilliseconds} мс',
      level: LogLevel.error,
    );
    rethrow;
  }
  if (timer.elapsedMilliseconds >= 50) {
    appJournal.add(
      'Сервис ядра · ожидание для $method · ${timer.elapsedMilliseconds} мс',
    );
  }
  return _client(endpoint).call(method, args, onCached: onCached);
}

Future<String> _endpoint() async {
  final address = Platform.isAndroid
      ? await const MethodChannel('aniparser/ipc')
            .invokeMethod<String>('endpoint')
            .timeout(const Duration(seconds: 30))
      : Platform.environment['ANIPARSER_IPC_SOCKET'];
  if (address == null || address.isEmpty)
    throw StateError('Нет адреса IPC-сервиса');
  return address;
}

IpcClient? _shared;
IpcClient _client(String endpoint) {
  if (_shared != null) return _shared!;
  if (!Platform.isAndroid) return _shared = IpcClient(endpoint);
  const channel = MethodChannel('aniparser/core');
  final client = IpcClient.embedded(
    (line) => channel.invokeMethod<void>('send', line),
  );
  channel.setMethodCallHandler((call) async {
    if (call.method == 'closed') {
      client.disconnected();
    } else if (call.method == 'frame') {
      try {
        client.receive(call.arguments as String);
      } catch (error) {
        client.disconnected(error);
      }
    }
  });
  return _shared = client;
}

Stream<RecordData> watchAccount() {
  late StreamController<RecordData> events;
  StreamSubscription<RecordData>? subscription;
  Timer? retry;
  bool stopped = false;
  late Future<void> Function() connectAccount;
  void reconnect() {
    if (!stopped) retry = Timer(const Duration(seconds: 5), connectAccount);
  }

  Future<void> subscribe() async {
    try {
      final address = await _endpoint();
      if (stopped) return;
      subscription = _client(address).watchAccount().listen(
        events.add,
        onError: (Object error) => reconnect(),
        onDone: reconnect,
        cancelOnError: true,
      );
    } catch (_) {
      reconnect();
    }
  }

  connectAccount = subscribe;
  events = StreamController(
    onListen: subscribe,
    onCancel: () async {
      stopped = true;
      retry?.cancel();
      await subscription?.cancel();
    },
  );
  return events.stream;
}
