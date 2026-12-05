import 'dart:collection';

import 'package:flutter/foundation.dart';

enum LogLevel { info, warning, error }

class LogEntry {
  const LogEntry(this.time, this.level, this.message);

  final DateTime time;
  final LogLevel level;
  final String message;

  String get clock => time.toIso8601String().substring(11, 23);
  String get exportLine => '${time.toIso8601String()} [${level.name}] $message';

  static LogEntry? fromNative(String line) {
    final parts = line.split('\t');
    if (parts.length != 3) return null;
    final time = int.tryParse(parts[0]);
    if (time == null) return null;
    return LogEntry(
      DateTime.fromMillisecondsSinceEpoch(time),
      LogLevel.values.firstWhere(
        (level) => level.name == parts[1],
        orElse: () => LogLevel.info,
      ),
      parts[2],
    );
  }
}

class AppJournal extends ChangeNotifier {
  final _entries = Queue<LogEntry>();
  bool _scheduled = false;

  List<LogEntry> get entries => List.unmodifiable(_entries);

  void add(String message, {LogLevel level = LogLevel.info}) {
    if (_entries.length == 500) _entries.removeLast();
    _entries.addFirst(LogEntry(DateTime.now(), level, message));
    // Image frame/error callbacks can run during a widget build.
    if (_scheduled) return;
    _scheduled = true;
    Future<void>.microtask(() {
      _scheduled = false;
      notifyListeners();
    });
  }

  void clear() {
    _entries.clear();
    notifyListeners();
  }
}

final appJournal = AppJournal();
