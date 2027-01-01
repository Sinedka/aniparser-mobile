import 'package:aniparser_mobile/app/theme.dart';
import 'package:aniparser_mobile/app/app.dart';
import 'package:aniparser_mobile/core/core_api.dart';
import 'package:aniparser_mobile/core/failure_message.dart';
import 'package:aniparser_mobile/features/account/notifications_page.dart';
import 'package:aniparser_mobile/features/home/home_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

RecordData event(String kind, int seq) => {
  'seq': seq,
  'kind': kind,
  'unread': true,
  'username': 'mira',
  'display_name': 'Мира',
  'created': 1798600000,
  'relation': 'private',
  'anime_id': 42,
  'title': kind == 'recommend' ? 'Небо' : '',
};

void main() {
  testWidgets(
    'unavailable episode subscriptions do not block inbox and read_all',
    (t) async {
      const channel = MethodChannel('aniparser/ipc');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        _,
      ) async {
        throw PlatformException(code: 'episodes');
      });
      final actions = <String>[];
      final item = event('recommend', 17);
      await t.pumpWidget(
        MaterialApp(
          home: NotificationsPage((method, args) async {
            actions.add(args['action']);
            if (args['action'] == 'read_all') item['unread'] = false;
            return {
              'notifications': [item],
            };
          }),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.text('Не удалось обновить подписки на серии.'),
        findsOneWidget,
      );
      await t.tap(find.text('Прочитать все'));
      await t.pumpAndSettle();
      expect(actions, ['inbox', 'read_all']);
      expect(item['unread'], isFalse);
    },
  );

  testWidgets('Android tray link opens the inbox without marking it read', (
    t,
  ) async {
    final calls = <String>[];
    await t.pumpWidget(
      AniParser(
        core: (method, args) async {
          if (method == 'friends') {
            calls.add(args['action']);
            return {
              'notifications': [event('recommend', 17)],
            };
          }
          return <RecordData>[];
        },
      ),
    );
    await t.binding.handlePushRoute('app://aniparser/notifications');
    await t.pumpAndSettle();
    expect(find.text('Вам советуют аниме'), findsOneWidget);
    expect(calls, ['inbox']);
  });
  testWidgets(
    'Bell sits left of downloads and reflects incoming and read snapshots',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 640);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final count = ValueNotifier(0);
      addTearDown(count.dispose);
      final item = event('recommend', 17);
      await t.pumpWidget(
        MaterialApp(
          theme: appTheme,
          builder: (_, child) =>
              NotificationScope(notifier: count, child: child!),
          home: Scaffold(
            drawer: const Drawer(),
            body: HomePage((method, args) async {
              if (method != 'friends') return <RecordData>[];
              if (args['action'] == 'read_all') {
                expect(args['seq'], 17);
                count.value = 0;
                item['unread'] = false;
              }
              return {
                'notifications': [item],
              };
            }),
          ),
        ),
      );
      await t.pumpAndSettle();
      final bell = find.byType(NotificationBell);
      Badge badge() => t.widget<Badge>(
        find.descendant(of: bell, matching: find.byType(Badge)),
      );
      expect(
        t.getCenter(bell).dx,
        lessThan(t.getCenter(find.byTooltip('Загрузки')).dx),
      );
      expect(badge().isLabelVisible, isFalse);
      count.value = 1;
      await t.pump();
      expect(badge().isLabelVisible, isTrue);
      expect(badge().backgroundColor, green);
      await t.tap(bell);
      await t.pumpAndSettle();
      expect(find.text('«Небо»'), findsOneWidget);
      expect(find.textContaining('private'), findsNothing);
      await t.tap(find.text('Прочитать все'));
      await t.pumpAndSettle();
      expect(find.text('Прочитать все'), findsNothing);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(badge().isLabelVisible, isFalse);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Tap marks only one recommendation and opens that title', (
    t,
  ) async {
    final items = [event('recommend', 5), event('request', 3)];
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme,
        routes: {'/anime/42': (_) => const Scaffold(body: Text('Карточка'))},
        home: NotificationsPage((method, args) async {
          if (args['action'] == 'read') {
            expect(args['seq'], 5);
            items.first['unread'] = false;
          }
          return {'notifications': items};
        }),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Вам советуют аниме'));
    await t.pumpAndSettle();
    expect(find.text('Карточка'), findsOneWidget);
    expect(items.first['unread'], isFalse);
    expect(items.last['unread'], isTrue);
  });
  testWidgets('Incoming notification opens the request ready for approval', (
    t,
  ) async {
    final item = event('request', 7);
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: NotificationsPage((method, args) async {
          if (args['action'] == 'list')
            return {
              'people': [
                {...item, 'state': 'incoming'},
              ],
              'suggestions': [],
            };
          if (args['action'] == 'read') item['unread'] = false;
          return {
            'notifications': [item],
          };
        }),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Новая заявка в друзья'));
    await t.pumpAndSettle();
    expect(find.text('Принять'), findsOneWidget);
    expect(find.text('@mira'), findsOneWidget);
  });
  testWidgets('Guest sees sign-in hint instead of server errors', (t) async {
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: NotificationsPage(
          (method, args) async => throw const CoreFailure('private', 401),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Войдите в аккаунт'), findsOneWidget);
    expect(find.textContaining('private'), findsNothing);
  });
}
