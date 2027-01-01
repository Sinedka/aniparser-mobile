import 'package:aniparser_mobile/app/theme.dart';
import 'package:aniparser_mobile/features/account/account_page.dart';
import 'package:aniparser_mobile/features/account/friend_status.dart';
import 'package:aniparser_mobile/features/lists/lists_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Account previews five accepted friends online first and opens the full list',
    (t) async {
      await t.binding.setSurfaceSize(const Size(320, 840));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final people = [
        for (var i = 0; i < 8; i++)
          <String, dynamic>{
            'state': i == 0 ? 'incoming' : 'friend',
            'profile_id': 'p$i',
            'username': 'viewer$i',
            'display_name': 'Друг $i',
            'presence': {
              'state': switch (i) {
                0 || 6 => 'online',
                7 => 'watching',
                2 => 'hidden',
                _ => 'offline',
              },
              if (i == 7) 'title': 'Небо',
            },
          },
      ];
      await t.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: Scaffold(
            body: AccountPage(
              (method, args) async {
                if (method == 'friends') {
                  if (args['action'] == 'profile')
                    return {
                      'username': 'viewer6',
                      'display_name': 'Друг 6',
                      'state': 'friend',
                      'activity': <String, dynamic>{'anime_id': 0},
                      'hearts': 1,
                    };
                  return {'people': people, 'suggestions': [], 'hearts': 7};
                }
                return {
                  'signed_in': true,
                  'profile': {'username': 'me'},
                };
              },
              active: true,
              onProfile: () {},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byType(FriendTile), findsNWidgets(5));
      expect(find.text('Друг 0'), findsNothing);
      expect(find.text('Друг 4'), findsNothing);
      expect(find.text('В сети'), findsOneWidget);
      expect(find.text('Не в сети'), findsNWidgets(2));
      expect(find.text('Смотрит · Небо'), findsOneWidget);
      expect(find.text('Статус скрыт'), findsOneWidget);
      expect(
        t.getTopLeft(find.text('Друг 7')).dy,
        lessThan(t.getTopLeft(find.text('Друг 1')).dy),
      );
      await t.tap(find.text('Друг 6'));
      await t.pumpAndSettle();
      expect(find.text('@viewer6'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('Ещё'), findsNothing);
      await t.ensureVisible(find.text('Друзья'));
      await t.pumpAndSettle();
      await t.tap(find.text('Друзья'));
      await t.pumpAndSettle();
      expect(find.text('Друзья · 7'), findsOneWidget);
      expect(find.text('В сети'), findsOneWidget);
      expect(find.text('Смотрит · Небо'), findsOneWidget);
      await t.scrollUntilVisible(
        find.text('Друг 5'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Друг 5'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('A friend author shows status even on narrow shelves', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 660));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: Scaffold(
          body: ListsPage(
            (method, args) async => {
              'lists': [
                {
                  'title': 'Длинное название подборки с переносом строки',
                  'description': 'Описание с переносом на следующую строку для тестирования карточки',
                  'author': 'Александра',
                  'size': 7,
                  'kind': 'top',
                  'score': 1,
                  'audience': 'all',
                  'presence': {
                    'state': 'watching',
                    'title': 'Длинное название аниме',
                  },
                },
              ],
            },
            shelf: true,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Смотрит ·'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
