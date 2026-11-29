import 'package:flutter/foundation.dart';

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
