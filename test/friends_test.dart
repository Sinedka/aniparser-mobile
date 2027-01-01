import 'package:aniparser_mobile/features/account/profile_link.dart';
import 'package:aniparser_mobile/app/app.dart';
import 'package:aniparser_mobile/app/theme.dart';
import 'package:aniparser_mobile/features/account/friends_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const code = '0123456789abcdef0123456789abcdef';
const link = 'https://aniparser.site/profile/#$code';
void main() {
  test('Only accepts links to AniParser profiles', () {
    expect(parseProfileLink(link), code);
    expect(parseProfileLink(' $code '), isNull);
    for (final bad in [
      'https://else.test/profile/#$code',
      link + '0',
      'https://aniparser.site.evil.test/profile/#$code',
      'a',
    ]) {
      expect(parseProfileLink(bad), isNull);
    }
  });
  testWidgets(
    'Profile link opens the person and requires a separate friend request',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 800);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      var sent = false;
      await t.pumpWidget(
        AniParser(
          core: (method, args) async {
            if (method == 'getAccount')
              return {
                'signed_in': true,
                'email': 'a@example.com',
                'profile': {'username': 'me'},
                'status': 'synced',
                'devices': [],
              };
            if (method == 'getAuthProviders') return {'providers': []};
            if (method != 'friends') return <String, dynamic>{};
            switch (args['action']) {
              case 'profile':
                expect(args['profile_id'], code);
                return {
                  'display_name': 'Саша',
                  'username': 'sasha',
                  'hearts': 0,
                  'state': sent ? 'outgoing' : 'none',
                };
              case 'request_profile':
                expect(args['profile_id'], code);
                sent = true;
                return <String, dynamic>{};
              default:
                return {
                  'people': [
                    if (sent)
                      {
                        'display_name': 'Саша',
                        'username': 'sasha',
                        'state': 'outgoing',
                        'relation': 'one',
                      },
                  ],
                  'suggestions': [],
                };
            }
          },
        ),
      );
      await t.binding.handlePushRoute('app://aniparser/profile?id=$code');
      await t.pumpAndSettle();
      expect(find.text('@sasha'), findsOneWidget);
      expect(sent, isFalse);
      await t.tap(find.text('Добавить в друзья'));
      await t.pumpAndSettle();
      expect(sent, isTrue);
      expect(find.text('Отменить заявку'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Approve, thank and open a recommended title', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 740);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    var accepted = false, thanked = false;
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme,
        routes: {'/anime/42': (_) => const Scaffold(body: Text('Карточка'))},
        home: FriendsPage((method, args) async {
          expect(method, 'friends');
          if (args['action'] == 'accept') {
            expect(args['relation'], 'rel');
            accepted = true;
          }
          if (args['action'] == 'thank') {
            expect(args['suggestion'], 'rec');
            thanked = true;
          }
          return {
            'people': [
              {
                'state': accepted ? 'friend' : 'incoming',
                'username': 'sasha',
                'display_name': 'Александр',
                'relation': 'rel',
              },
            ],
            'suggestions': [
              if (accepted)
                {
                  'relation': 'rel',
                  'anime_id': 42,
                  'suggestion': 'rec',
                  'mine': false,
                  'thanked': thanked,
                  'title': 'Любимое аниме',
                },
            ],
          };
        }),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(String label) async {
      await t.tap(find.text(label));
      await t.pumpAndSettle();
    }

    await tap('Заявки · 1');
    await tap('Принять');
    expect(accepted, isTrue);
    await tap('Советы · 1');
    await tap('Спасибо');
    expect(thanked, isTrue);
    await tap('Любимое аниме');
    expect(find.text('Карточка'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Friends shares a stable profile link and opens a pasted profile',
    (t) async {
      await t.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: FriendsPage((method, args) async {
            if (args['action'] == 'profile')
              return {
                'username': 'sasha',
                'display_name': 'Саша',
                'mine': true,
                'state': 'none',
                'hearts': 2,
              };
            expect(args['action'], 'list');
            return {'profile_id': code, 'people': [], 'suggestions': []};
          }),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Поделиться профилем'), findsOneWidget);
      expect(find.text('Создать ссылку'), findsNothing);
      await t.tap(find.text('Открыть профиль по ссылке'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), link);
      await t.pumpAndSettle();
      await t.tap(find.text('Посмотреть'));
      await t.pumpAndSettle();
      expect(find.text('@sasha'), findsOneWidget);
      expect(find.text('Добавить в друзья'), findsNothing);
    },
  );
  testWidgets('Only a confirmed friend can be selected to receive an anime', (
    t,
  ) async {
    Map<String, dynamic>? sent;
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => recommendAnime(
                ctx,
                (method, args) async {
                  if (args['action'] == 'recommend') {
                    sent = args;
                    return <String, dynamic>{};
                  }
                  return {
                    'people': [
                      {
                        'state': 'incoming',
                        'username': 'pending',
                        'display_name': 'Заявка',
                        'relation': 'pending',
                      },
                      {
                        'state': 'friend',
                        'username': 'sasha',
                        'display_name': 'Саша',
                        'relation': 'accepted',
                      },
                    ],
                  };
                },
                42,
                'Любимое аниме',
              ),
              child: const Text('Выбрать'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Выбрать'));
    await t.pumpAndSettle();
    expect(find.text('@pending'), findsNothing);
    expect(sent, isNull);
    await t.tap(find.text('@sasha'));
    await t.pumpAndSettle();
    expect(sent, {
      'action': 'recommend',
      'relation': 'accepted',
      'anime_id': 42,
      'title': 'Любимое аниме',
    });
    expect(find.text('Отправлено @sasha'), findsOneWidget);
  });
}
