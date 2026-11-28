import 'dart:convert';
import 'dart:ffi';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

typedef RecordData = Map<String, dynamic>;
typedef CoreCall = Future<dynamic> Function(String method, RecordData args);

Future<dynamic> callCore(String method, RecordData args) =>
    Isolate.run(() => _request({'method': method, ...args}));

dynamic _request(RecordData request) {
  final library = DynamicLibrary.open('libaniparser_bridge.so');
  final call = library
      .lookupFunction<
        Pointer<Utf8> Function(Pointer<Utf8>),
        Pointer<Utf8> Function(Pointer<Utf8>)
      >('aniparser_call');
  final release = library
      .lookupFunction<
        Void Function(Pointer<Utf8>),
        void Function(Pointer<Utf8>)
      >('aniparser_free');
  final input = jsonEncode(request).toNativeUtf8();
  try {
    final output = call(input);
    if (output == nullptr) throw StateError('Нет памяти для ответа ядра');
    try {
      final reply = jsonDecode(output.toDartString()) as RecordData;
      if (reply.containsKey('error'))
        throw StateError(reply['error'] as String);
      return reply['value'];
    } finally {
      release(output);
    }
  } finally {
    malloc.free(input);
  }
}
