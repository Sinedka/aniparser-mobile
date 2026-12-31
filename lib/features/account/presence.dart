import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../app/offline_mode.dart';
import '../../core/core_api.dart';

typedef Watching = ({int id, String title});

class Presence extends InheritedWidget {
  const Presence(this.reporter, {super.key, required super.child});
  final PresenceReporter reporter;

  static PresenceReporter? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Presence>()?.reporter;

  @override
  bool updateShouldNotify(Presence oldWidget) => oldWidget.reporter != reporter;
}

// The app, not the background sync service, owns the online heartbeat.
class PresenceReporter with WidgetsBindingObserver {
  PresenceReporter(this.core, this.offline) {
    WidgetsBinding.instance.addObserver(this);
    offline.addListener(changed);
  }

  final CoreCall core;
  final OfflineMode offline;
  String? _account;
  Timer? _timer;
  Timer? _debounce;
  Watching? _watching;
  bool _foreground =
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
  bool _sending = false, _pending = false, _disposed = false;

  void account(String? identity) {
    if (identity == _account) return;
    _account = identity;
    _timer?.cancel();
    _debounce?.cancel();
    if (identity != null) {
      _timer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (_foreground || _watching != null) send();
      });
      changed();
    }
  }

  void watching(Watching? value) {
    if (_watching == value) return;
    _watching = value;
    changed();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) return;
    _foreground = state == AppLifecycleState.resumed;
    changed();
  }

  void changed() {
    _debounce?.cancel();
    if (_disposed || _account == null || offline.active) return;
    _debounce = Timer(const Duration(milliseconds: 450), send);
  }

  Future<void> send() async {
    if (_disposed || _account == null || offline.active) return;
    if (_sending) {
      _pending = true;
      return;
    }
    _sending = true;
    try {
      await core('friends', {
        'action': 'presence',
        'online': _foreground || _watching != null,
        if (_watching case final current?) ...{
          'anime_id': current.id,
          'title': current.title,
        },
      });
    } catch (_) {
      // A missed heartbeat expires on the server without affecting playback.
    } finally {
      _sending = false;
      if (_pending) {
        _pending = false;
        changed();
      }
    }
  }

  void dispose() {
    _disposed = true;
    offline.removeListener(changed);
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _debounce?.cancel();
  }
}
