import 'dart:io';

import 'package:flutter/services.dart';

import 'core_api.dart';
import 'ipc_client.dart';

Future<dynamic> callCore(
  String method,
  RecordData args, {
  CachedResult? onCached,
}) async {
  final endpoint = Platform.isAndroid
      ? await const MethodChannel('aniparser/ipc')
            .invokeMethod<String>('endpoint')
            .timeout(const Duration(seconds: 30))
      : Platform.environment['ANIPARSER_IPC_SOCKET'];
  if (endpoint == null || endpoint.isEmpty)
    throw StateError('Нет адреса IPC-сервиса');
  return IpcClient(endpoint).call(method, args, onCached: onCached);
}
