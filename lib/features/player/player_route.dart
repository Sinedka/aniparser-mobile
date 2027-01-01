import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/core_api.dart';
import '../../core/failure_message.dart';
import '../downloads/download_queue.dart';
import 'playback_sources.dart';
import 'player_page.dart';

// Deep links can cover one player and subsequently open another. Android
// orientation/UI preferences belong to the entire stack of active players.
int _playerRoutes = 0;

Future<void> openPlayer(
  BuildContext context,
  CoreCall core,
  RecordData anime, {
  List<RecordData>? availableSources,
  PlaybackSelection? selection,
}) async {
  final downloads = DownloadScope.read(context);
  _playerRoutes++;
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
            downloads: downloads,
          ),
        ),
      );
  } on PlatformException catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            failureMessage(
              error,
              'Не удалось открыть плеер. Повторите попытку.',
            ),
          ),
        ),
      );
    }
  } finally {
    if (--_playerRoutes == 0) {
      try {
        await Future.wait([
          SystemChrome.setPreferredOrientations([]),
          SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge),
        ]);
      } on PlatformException {
        // The parent screen is still usable if Android rejects the window hints.
      }
    }
  }
}
