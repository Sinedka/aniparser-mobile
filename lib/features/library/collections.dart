import 'package:flutter/foundation.dart';

import 'dart:ui' show Color;

const groups = {
  'history': 'История',
  'favorites': 'Избранное',
  'watching': 'Смотрю',
  'planned': 'В планах',
  'completed': 'Просмотрено',
  'dropped': 'Брошено',
};

// Re-read local collections after a successful core mutation.
final libraryRevision = ValueNotifier(0);

enum WatchStatus {
  unwatched(0, null, Color(0xff9ca3af)),
  planned(1, 'planned', Color(0xff22c55e)),
  watching(2, 'watching', Color(0xff8b5cf6)),
  completed(3, 'completed', Color(0xff3b82f6)),
  dropped(5, 'dropped', Color(0xffef4444));

  const WatchStatus(this.code, this.collection, this.color);

  final int code;
  final String? collection;
  final Color color;

  String get label => groups[collection] ?? 'Не смотрел';

  static WatchStatus fromCode(Object? code) => values.firstWhere(
    (status) => status.code == code,
    orElse: () => unwatched,
  );
}
