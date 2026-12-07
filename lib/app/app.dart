import 'package:material_ui/material_ui.dart';

import '../core/core_api.dart';
import '../core/ipc_core.dart';
import '../diagnostics/journal.dart';
import '../features/anime/anime_details_page.dart';
import '../features/schedule/schedule_page.dart';
import '../features/settings/logs_page.dart';
import '../features/settings/player_settings_page.dart';
import '../features/settings/settings_page.dart';
import 'app_shell.dart';
import 'theme.dart';

class AniParser extends StatefulWidget {
  const AniParser({super.key, this.core = callCore});
  final CoreCall core;

  @override
  State<AniParser> createState() => _AniParserState();
}

class _AniParserState extends State<AniParser> {
  final _navigationJournal = _NavigationJournal();

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'AniParser',
    debugShowCheckedModeBanner: false,
    theme: appTheme,
    navigatorObservers: [_navigationJournal],
    onGenerateRoute: (settings) {
      final uri = Uri.parse(settings.name ?? '/');
      final animeId = uri.pathSegments.firstOrNull == 'anime'
          ? int.tryParse(uri.pathSegments.last)
          : null;
      final genreId = int.tryParse(
        uri.queryParameters['genre'] ?? '',
        radix: 10,
      );
      return MaterialPageRoute<void>(
        settings: settings,
        // Let arriving card data replace the skeleton during the transition.
        allowSnapshotting: animeId == null,
        builder: (_) {
          if (uri.path == '/schedule') return SchedulePage(widget.core);
          if (uri.path == '/settings/logs') return const LogsPage();
          if (uri.path == '/settings') return const SettingsPage();
          if (uri.path == '/settings/player')
            return PlayerSettingsPage(widget.core);
          if (animeId != null) return AnimeDetailsPage(widget.core, animeId);
          return AppShell(
            widget.core,
            initialTab:
                const {'/search': 1, '/library': 2, '/account': 3}[uri.path] ??
                0,
            collection: uri.queryParameters['tab'] ?? 'history',
            initialSearchFilters: {
              if (uri.path == '/search' && genreId != null && genreId > 0)
                'genres': [genreId.toString()],
            },
          );
        },
      );
    },
  );
}

class _NavigationJournal extends NavigatorObserver {
  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    final name = topRoute.settings.name;
    if (name == null) return;
    final path = Uri.tryParse(name)?.path ?? '/';
    final section = path.split('/').skip(1).firstOrNull;
    final screen = switch (section) {
      'anime' => 'Карточка аниме',
      'watch' => 'Плеер',
      'schedule' => 'Расписание',
      'settings' => switch (path) {
        '/settings/logs' => 'Журналы',
        '/settings/player' => 'Настройки плеера',
        _ => 'Настройки',
      },
      'search' => 'Поиск',
      'library' => 'Моё',
      'account' => 'Аккаунт',
      _ => 'Главная',
    };
    appJournal.add('Экран · $screen');
  }
}
