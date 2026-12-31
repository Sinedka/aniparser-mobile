import 'dart:async';
import 'dart:io';

import 'package:aniparser_mobile/core/failure_message.dart';
import 'package:aniparser_mobile/core/ipc_client.dart';

// Start the upstream executable with private test data and socket paths.
class TestCoreServer {
  TestCoreServer._(this.directory, this.process, this.client);

  final Directory directory;
  final Process process;
  final IpcClient client;

  static Future<TestCoreServer> start({
    Map<String, String>? environment,
    Directory? data,
  }) async {
    final directory =
        data ?? await Directory.systemTemp.createTemp('aniparser-ipc-');
    final path = '${directory.path}/core.sock';
    final executable =
        Platform.environment['ANIPARSER_SERVER'] ??
        'out/host/server/aniparser_server';
    final process = await Process.start(
      executable,
      [path],
      environment: {...?environment, 'ANIPARSER_DATA_DIR': directory.path},
    );
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    final server = TestCoreServer._(directory, process, IpcClient(path));
    try {
      final deadline = Stopwatch()..start();
      while (true) {
        try {
          final hello = await server.client.request('hello');
          if (hello['protocol'] != 5 || hello['transport'] != 'json-lines') {
            throw StateError('Unexpected IPC protocol: $hello');
          }
          return server;
        } catch (error) {
          if (error is! SocketException && error is! CoreFailure) rethrow;
          if (deadline.elapsed > const Duration(seconds: 5)) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      }
    } catch (_) {
      await server.stop(removeData: data == null);
      rethrow;
    }
  }

  Future<void> stop({bool removeData = true}) async {
    client.disconnected();
    process.kill();
    await process.exitCode;
    if (removeData) await directory.delete(recursive: true);
  }
}
