import 'dart:async';
import 'dart:io';

import 'package:aniparser_core/policy.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

class OfflineMode extends ChangeNotifier with WidgetsBindingObserver {
  OfflineMode({bool? monitor}) : monitor = monitor ?? Platform.isAndroid {
    if (!this.monitor) return;
    ready = false;
    WidgetsBinding.instance.addObserver(this);
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'connection' && !_closed) {
        _setOnline(call.arguments == true);
      }
    });
    unawaited(refresh());
  }

  final bool monitor;
  static const _channel = OptionalMethodChannel('aniparser/offline');
  bool ready = true;
  bool _closed = false;
  bool _online = true;
  bool _manual = false;
  int _revision = 0;
  bool get online => _online;
  bool get manual => _manual;
  bool get active =>
      decide<bool>('offline', {'manual': _manual, 'online': _online});

  void _setOnline(bool value) {
    if (value == _online) return;
    _online = value;
    notifyListeners();
  }

  Future<void> refresh() async {
    if (!monitor) return;
    final revision = ++_revision;
    try {
      final state = await _channel
          .invokeMapMethod<String, dynamic>('status')
          .timeout(const Duration(seconds: 2));
      if (_closed || revision != _revision || state == null) return;
      if (!ready) _manual = state['manual'] == true;
      _setOnline(state['online'] != false);
    } on Exception {
      // Keep the last known state if Android is temporarily unavailable.
    } finally {
      if (!_closed && !ready && revision == _revision) {
        ready = true;
        notifyListeners();
      }
    }
  }

  Future<void> setManual(bool enabled) async {
    if (_manual == enabled) return;
    _manual = enabled;
    notifyListeners();
    if (!monitor) return;
    try {
      await _channel.invokeMethod<void>('manual', enabled);
    } on PlatformException {
      // Manual selection still applies to the current session.
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(refresh());
  }

  @override
  void dispose() {
    _closed = true;
    if (monitor) {
      WidgetsBinding.instance.removeObserver(this);
      _channel.setMethodCallHandler(null);
    }
    super.dispose();
  }
}

class OfflineScope extends InheritedNotifier<OfflineMode> {
  const OfflineScope(OfflineMode mode, {super.key, required super.child})
    : super(notifier: mode);
  static OfflineMode? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OfflineScope>()?.notifier;
}
