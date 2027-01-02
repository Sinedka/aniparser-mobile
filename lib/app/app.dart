import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/core_api.dart';
import '../core/ipc_core.dart';
import '../diagnostics/journal.dart';
import '../features/account/notifications_page.dart';
import '../features/account/presence.dart';
import '../features/account/person_page.dart';
import '../features/account/profile_link.dart';
import '../features/anime/anime_details_page.dart';
import '../features/downloads/download_queue.dart';
import '../features/downloads/downloads_page.dart';
import '../features/library/collections.dart';
import '../features/schedule/schedule_page.dart';
import '../features/lists/list_detail.dart';
import '../features/lists/list_api.dart';
import '../features/settings/account_settings_page.dart';
import '../features/settings/logs_page.dart';
import '../features/settings/player_settings_page.dart';
import '../features/settings/settings_page.dart';
import '../features/library/poster_statuses.dart';
import '../features/updates/app_updates.dart';
import 'app_shell.dart';
import 'offline_mode.dart';
import 'theme.dart';

class AniParser extends StatefulWidget {
  const AniParser({super.key, this.core = callCore, this.messengerKey});
  final GlobalKey<ScaffoldMessengerState>? messengerKey;
  final CoreCall core;

  @override
  State<AniParser> createState() => _AniParserState();
}

class _AniParserState extends State<AniParser> {
  StreamSubscription<RecordData>? syncEvents;
  final sessionRevision = ValueNotifier<int>(0);
  final unread = ValueNotifier<int>(0);
  int? remoteRevision;
  void subscribe() {
    syncEvents?.cancel();
    remoteRevision = null;
    unread.value = 0;
    if (widget.core != callCore) return;
    syncEvents = watchAccount().listen((snapshot) {
      presence.account(
        snapshot['signed_in'] == true && snapshot['status'] != 'expired'
            ? snapshot['email'] as String?
            : null,
      );
      unread.value = snapshot['signed_in'] == true
          ? snapshot['unread_notifications'] ?? 0
          : 0;
      if (snapshot['status'] != 'syncing') {
        unawaited(
          const OptionalMethodChannel('aniparser/ipc')
              .invokeMethod<void>(
                'friendAlerts',
                snapshot['signed_in'] == true &&
                    snapshot['status'] != 'expired',
              )
              .catchError((Object _) {}),
        );
      }
      final revision = snapshot['library_revision'] as int?;
      if (remoteRevision != revision &&
          (remoteRevision != null || (revision ?? 0) > 0)) {
        libraryRevision.value++;
        unawaited(
          const OptionalMethodChannel('aniparser/ipc')
              .invokeMethod<dynamic>('episodeAlerts')
              .catchError((Object _) => null),
        );
      }
      remoteRevision = revision;
    });
  }

  @override
  void initState() {
    super.initState();
    subscribe();
    updates.start();
  }

  final _navigationJournal = _NavigationJournal();
  final offline = OfflineMode();
  late final updates = AppUpdates(
    offline,
    enabled: Platform.isAndroid && widget.core == callCore,
  );
  late PresenceReporter presence = PresenceReporter(widget.core, offline);
  late DownloadQueue downloads = DownloadQueue(widget.core);

  @override
  void didUpdateWidget(AniParser oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.core != widget.core) {
      presence.dispose();
      presence = PresenceReporter(widget.core, offline);
      subscribe();
      downloads.dispose();
      downloads = DownloadQueue(widget.core);
    }
  }

  @override
  void dispose() {
    syncEvents?.cancel();
    sessionRevision.dispose();
    unread.dispose();
    presence.dispose();
    updates.dispose();
    offline.dispose();
    downloads.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'AniParser',
    scaffoldMessengerKey: widget.messengerKey,
    debugShowCheckedModeBanner: false,
    theme: appTheme,
    builder: (_, child) => NotificationScope(
      notifier: unread,
      child: OfflineScope(
        offline,
        child: UpdateScope(
          updates,
          child: Presence(
            presence,
            child: DownloadScope(
              downloads,
              child: ValueListenableBuilder(
                valueListenable: libraryRevision,
                child: child!,
                builder: (_, revision, navigator) =>
                    PosterStatuses(widget.core, child: navigator!),
              ),
            ),
          ),
        ),
      ),
    ),
    navigatorObservers: [_navigationJournal],
    onGenerateRoute: (settings) {
      final core = widget.core;
      final uri = Uri.tryParse(settings.name ?? '/') ?? Uri(path: '/');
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
          final profileId = uri.queryParameters['id'];
          if (uri.path == '/profile' &&
              profileId != null &&
              profileIdPattern.hasMatch(profileId))
            return PersonPage(core, profileId);
          final key = uri.queryParameters['key'];
          if (uri.path == '/list' && key != null && listKey.hasMatch(key))
            return ListDetail(core, key);
          if (uri.path == '/schedule')
            return OfflineGate(child: SchedulePage(core));
          if (uri.path == '/settings/account') {
            return AccountSettingsPage(
              core,
              onSignedOut: () {
                unread.value = 0;
                sessionRevision.value++;
              },
            );
          }
          if (uri.path == '/settings/logs') return const LogsPage();
          if (uri.path == '/settings') return const SettingsPage();
          if (uri.path == '/notifications') return NotificationsPage(core);
          if (uri.path == '/downloads')
            return const OfflineGate(child: DownloadsPage());
          if (uri.path == '/settings/player') return PlayerSettingsPage(core);
          if (animeId != null)
            return OfflineGate(child: AnimeDetailsPage(core, animeId));
          return OfflineGate(
            child: ValueListenableBuilder<int>(
              valueListenable: sessionRevision,
              builder: (_, revision, _) => AppShell(
                core,
                sessionRevision: revision,
                initialTab:
                    const {
                      '/search': 1,
                      '/library': 2,
                      '/account': 3,
                    }[uri.path] ??
                    0,
                collection: uri.queryParameters['tab'] ?? 'history',
                initialSearchFilters: {
                  if (uri.path == '/search' && genreId != null && genreId > 0)
                    'genres': [genreId.toString()],
                },
              ),
            ),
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
      'downloads' => 'Загрузки',
      'notifications' => 'Уведомления',
      'settings' => switch (path) {
        '/settings/logs' => 'Журналы',
        '/settings/player' => 'Настройки плеера',
        _ => 'Настройки',
      },
      'search' => 'Поиск',
      'list' => 'Подборка',
      'library' => 'Моё',
      'account' => 'Аккаунт',
      'profile' => 'Профиль',
      _ => 'Главная',
    };
    appJournal.add('Экран · $screen');
  }
}
