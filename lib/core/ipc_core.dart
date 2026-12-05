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
    final address = Platform.isAndroid
        ? await const MethodChannel('aniparser/ipc')
              .invokeMethod<String>('endpoint')
              .timeout(const Duration(seconds: 30))
        : Platform.environment['ANIPARSER_IPC_SOCKET'];
    if (address == null || address.isEmpty)
      throw StateError('Нет адреса IPC-сервиса');
    endpoint = address;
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
