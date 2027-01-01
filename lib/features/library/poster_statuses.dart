import 'dart:async';

import 'package:flutter/widgets.dart';

import '../../core/core_api.dart';
import 'collections.dart';

/// One cache per library revision. A late reply can only update its old cache.
class PosterStatuses extends InheritedWidget {
  PosterStatuses(this.core, {super.key, required super.child});

  final CoreCall core;
  final _cache = <int, ValueNotifier<WatchStatus?>>{};
  final _pending = <int, ValueNotifier<WatchStatus?>>{};

  static PosterStatuses? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PosterStatuses>();

  @override
  bool updateShouldNotify(PosterStatuses oldWidget) => true;

  ValueNotifier<WatchStatus?> lookup(int id) {
    final existing = _cache[id];
    if (existing != null) return existing;
    if (_cache.length >= 2048) _cache.remove(_cache.keys.first);
    final result = _cache[id] = ValueNotifier<WatchStatus?>(null);
    if (_pending.isEmpty) scheduleMicrotask(_flush);
    _pending[id] = result;
    return result;
  }

  Future<void> _flush() async {
    final ids = _pending.keys.take(256).toList();
    final targets = [for (final id in ids) _pending.remove(id)!];
    if (_pending.isNotEmpty) scheduleMicrotask(_flush);
    try {
      final codes = await core('getStatuses', {'anime_ids': ids}) as List;
      if (codes.length != ids.length) throw const FormatException();
      for (var i = 0; i < ids.length; i++) {
        targets[i].value = WatchStatus.fromCode(codes[i]);
      }
    } catch (_) {
      // Keep posters usable during a disconnect and allow the next lookup to retry.
      for (var i = 0; i < ids.length; i++) {
        if (identical(_cache[ids[i]], targets[i])) _cache.remove(ids[i]);
      }
    }
  }
}
