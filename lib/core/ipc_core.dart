import 'dart:async';
import 'dart:convert';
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
  return IpcClient(endpoint).call(method, args, onCached: onCached);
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

// A dedicated IPC connection keeps the subscription independent of the
// short-lived sockets used for commands. Disconnect releases the Core token.
Stream<RecordData> watchAccount() {
  late StreamController<RecordData> events;
  Socket? socket;
  Timer? retry;
  bool stopped = false;
  Future<void> connect() async {
    try {
      final endpoint = await _endpoint();
      if (stopped) return;
      final client = await Socket.connect(
        InternetAddress(endpoint, type: InternetAddressType.unix),
        0,
        timeout: const Duration(seconds: 5),
      );
      if (stopped) {
        client.destroy();
        return;
      }
      socket = client;
      client.writeln(jsonEncode({'id': 1, 'method': 'subscribeSync'}));
      await client.flush();
      await for (final line
          in client
              .cast<List<int>>()
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
        final reply = jsonDecode(line);
        if (stopped ||
            reply is! RecordData ||
            reply['id'] != 1 ||
            reply['ok'] != true)
          break;
        final snapshot = reply['account'];
        if (snapshot is RecordData) events.add(snapshot);
      }
    } catch (_) {
      // The Android service can restart independently of the activity.
    } finally {
      socket?.destroy();
      socket = null;
      if (!stopped) retry = Timer(const Duration(seconds: 5), connect);
    }
  }

  events = StreamController(
    onListen: connect,
    onCancel: () {
      stopped = true;
      retry?.cancel();
      socket?.destroy();
    },
  );
  return events.stream;
}
