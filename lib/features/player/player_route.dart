import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import 'playback_sources.dart';
import 'player_page.dart';

Future<void> openPlayer(
  BuildContext context,
  CoreCall core,
  RecordData anime, {
  List<RecordData>? availableSources,
  PlaybackSelection? selection,
}) async {
  try {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (context.mounted)
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          settings: RouteSettings(name: '/watch/${anime['anime_id']}'),
          builder: (_) => PlayerPage(
            core,
            anime,
            availableSources: availableSources,
            selection: selection,
          ),
        ),
      );
  } finally {
    await SystemChrome.setPreferredOrientations([]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
}
