import 'package:material_ui/material_ui.dart';

import '../core/core_api.dart';
import '../core/native_core.dart';
import '../features/anime/anime_details_page.dart';
import '../features/schedule/schedule_page.dart';
import '../features/settings/settings_page.dart';
import 'app_shell.dart';
import 'theme.dart';

class AniParser extends StatelessWidget {
  const AniParser({super.key, this.core = callCore});
  final CoreCall core;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'AniParser',
    debugShowCheckedModeBanner: false,
    theme: appTheme,
    onGenerateRoute: (settings) {
      final uri = Uri.parse(settings.name ?? '/');
      return MaterialPageRoute<void>(
        settings: settings,
        builder: (_) {
          if (uri.path == '/schedule') return SchedulePage(core);
          if (uri.path == '/settings') return const SettingsPage();
          if (uri.pathSegments.firstOrNull == 'anime') {
            final id = int.tryParse(uri.pathSegments.last);
            if (id != null) return AnimeDetailsPage(core, id);
          }
          return AppShell(
            core,
            initialTab:
                const {'/search': 1, '/library': 2, '/account': 3}[uri.path] ??
                0,
            collection: uri.queryParameters['tab'] ?? 'history',
          );
        },
      );
    },
  );
}
