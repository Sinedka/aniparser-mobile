import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:aniparser_core/downloads.dart';

import '../../core/core_api.dart';
import '../../core/failure_message.dart' as errors;

export 'package:aniparser_core/downloads.dart';

class DownloadQueue extends DownloadManager with ChangeNotifier {
  DownloadQueue(CoreCall core, {bool? background})
    : super(core, background: background ?? Platform.isAndroid) {
    initialize();
  }

  static const _channel = OptionalMethodChannel('aniparser/ipc');

  @override
  Future<String?> downloadIndex() =>
      _channel.invokeMethod<String>('downloadIndex');

  @override
  Future<void> startDownloads(bool foreground) =>
      const MethodChannel('aniparser/ipc')
          .invokeMethod<void>('startDownloads', foreground);

  @override
  Future<RecordData?> storageInfo() =>
      _channel.invokeMapMethod<String, dynamic>('downloadStorage');

  @override
  String failureMessage(Object? cause, String fallback) =>
      errors.failureMessage(cause, fallback);

  @override
  void dispose() {
    close();
    super.dispose();
  }
}

class DownloadScope extends InheritedNotifier<DownloadQueue> {
  const DownloadScope(DownloadQueue queue, {super.key, required super.child})
    : super(notifier: queue);

  static DownloadQueue? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DownloadScope>()?.notifier;

  static DownloadQueue? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DownloadScope>()?.notifier;
}
