import 'package:aniparser_mobile/app/offline_mode.dart';
import 'package:aniparser_mobile/app/theme.dart';
import 'package:aniparser_mobile/core/core_api.dart';
import 'package:aniparser_mobile/features/account/friends_page.dart';
import 'package:aniparser_mobile/features/account/presence.dart';
import 'package:aniparser_mobile/features/settings/privacy_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'A profile opens from friends, shows only allowed lists, opens anime and sends a request',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 760);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      var state = 'friend';
      bool liked = false;
      const person = {
        'username': 'alex',
        'bio': 'Люблю комедии',
        'display_name': 'Саша',
        'profile_id': 'public',
        'relation': 'r',
      };
      Future<dynamic> core(String method, RecordData args) async {
        if (method == 'details')
          return <String, dynamic>{
            'anime_id': 42,
            'title': 'Небо',
            'save_data': {'episode': '7', 'time': 30},
          };
        switch (args['action']) {
          case 'list':
            return {
              'people': [
                <String, dynamic>{...person, 'state': state},
              ],
              'suggestions': [],
            };
          case 'profile':
            expect(args['profile_id'], 'public');
            return <String, dynamic>{
              ...person,
              'state': state,
              'lists': <String, dynamic>{'completed': 1},
              'activity': <String, dynamic>{'anime_id': 42, 'title': 'Небо'},
              'liked': liked,
              'hearts': liked ? 1 : 0,
            };
          case 'heart':
            liked = args['liked'];
            return <String, dynamic>{'liked': liked, 'hearts': liked ? 1 : 0};
          case 'remove':
            expect(args['relation'], 'r');
            state = 'none';
            break;
          case 'request_profile':
            expect(args['profile_id'], 'public');
            state = 'outgoing';
            break;
          case 'profile_list':
            expect(args['section'], 'completed');
            return {
              'ids': [42],
            };
        }
        return <String, dynamic>{};
      }

      await t.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: FriendsPage(core),
          routes: {'/anime/42': (_) => const Scaffold(body: Text('Карточка'))},
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.text('Саша'));
      expect(find.text('Люблю комедии'), findsOneWidget);
      expect(find.text('Избранное'), findsNothing);
      await tap(find.byTooltip('Поставить сердечко'));
      expect(liked, true);
      await tap(find.byTooltip('Убрать сердечко'));
      expect(liked, false);
      await tap(find.text('Небо'));
      expect(find.text('Карточка'), findsOneWidget);
      Navigator.pop(t.element(find.text('Карточка')));
      await t.pumpAndSettle();
      await tap(find.text('Просмотрено'));
      expect(find.text('Небо'), findsOneWidget);
      expect(find.textContaining('Серия 7'), findsNothing);
      await t.pageBack();
      await t.pumpAndSettle();
      await tap(find.text('Удалить из друзей'));
      await tap(find.text('Удалить'));
      await tap(find.text('Добавить в друзья'));
      expect(find.text('Отменить заявку'), findsOneWidget);
    },
  );
  testWidgets('Each privacy setting is saved independently', (t) async {
    final values = <String, dynamic>{
      for (final k in [
        'history',
        'favorites',
        'watching',
        'planned',
        'completed',
        'dropped',
        'activity',
      ])
        k: 'friends',
    };
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: PrivacyPage((method, args) async {
          if (args['action'] == 'set_privacy')
            values[args['section']] = args['visibility'];
          return {'privacy': values};
        }),
      ),
    );
    await t.pumpAndSettle();
    for (final label in [
      'Статус и текущее аниме',
      'Никто',
      'Избранное',
      'Все',
    ]) {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }
    expect(values['activity'], 'none');
    expect(values['favorites'], 'all');
    expect(values['history'], 'friends');
  });
  testWidgets('Playback presence stops on pause, background and sign out', (
    t,
  ) async {
    final sent = <RecordData>[];
    final offline = OfflineMode(monitor: false);
    final reporter = PresenceReporter((method, args) async {
      sent.add(args);
      return {};
    }, offline);
    addTearDown(offline.dispose);
    const tick = Duration(milliseconds: 500);
    reporter.didChangeAppLifecycleState(AppLifecycleState.resumed);
    reporter.account('me');
    reporter.watching((id: 42, title: 'Небо'));
    await t.pump(tick);
    expect(sent.single['anime_id'], 42);
    reporter.watching(null);
    await t.pump(tick);
    expect(sent.last, {'online': true, 'action': 'presence'});
    reporter.didChangeAppLifecycleState(AppLifecycleState.paused);
    await t.pump(tick);
    expect(sent.last['online'], false);
    reporter.account(null);
    await t.pump(const Duration(seconds: 60));
    expect(sent.length, 3);
    reporter.dispose();
  });
}
