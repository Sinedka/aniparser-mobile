import 'package:aniparser_mobile/app/app.dart';
import 'package:aniparser_mobile/app/theme.dart';
import 'package:aniparser_mobile/features/account/friends_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const code = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
const link = 'https://aniparser.site/invite/#$code';
void main() {
  test('Only accepts AniParser invitation URLs and full codes', () {
    expect(inviteCode(link), code);
    expect(inviteCode(' $code '), code);
    for (final bad in [
      'https://else.test/invite/#$code',
      link + '0',
      'https://aniparser.site.evil.test/invite/#$code',
      'a',
    ]) {
      expect(inviteCode(bad), isNull);
    }
  });
  testWidgets(
    'Invite link previews the sender without automatically applying',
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
              case 'preview':
                expect(args['code'], code);
                return {'display_name': 'Саша', 'username': 'sasha'};
              case 'request':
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
      await t.binding.handlePushRoute('app://aniparser/account?invite=$code');
      await t.pumpAndSettle();
      await t.tap(find.text('Приглашение в друзья'));
      await t.pumpAndSettle();
      expect(find.text('@sasha'), findsOneWidget);
      expect(sent, isFalse);
      await t.tap(find.text('Отправить заявку'));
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
    'Reusable invite survives reopening, rotates only on confirmation and can be revoked',
    (t) async {
      String? current;
      int creates = 0;
      Future<dynamic> core(String method, Map<String, dynamic> args) async {
        switch (args['action']) {
          case 'create_shared':
            creates++;
            current = creates == 1
                ? link
                : 'https://aniparser.site/invite/#ABCDEFGHIJKLMNOPQRSTUVWXYZ'
                      .replaceFirst('ABC', 'XYZ');
            return {'url': current, 'reusable': true};
          case 'revoke':
            current = null;
            return <String, dynamic>{};
          default:
            expect(args['action'], 'list_shared');
            return {
              'people': [],
              'suggestions': [],
              'expires': 0,
              if (current != null) ...{'reusable': true, 'url': current},
            };
        }
      }

      Future<void> tap(String label) async {
        await t.ensureVisible(find.text(label));
        await t.pumpAndSettle();
        await t.tap(find.text(label));
        await t.pumpAndSettle();
      }

      Future<void> open() async {
        await t.pumpWidget(
          MaterialApp(
            home: FriendsPage(core, key: UniqueKey()),
            theme: appTheme,
          ),
        );
        await t.pumpAndSettle();
      }

      await open();
      await tap('Создать ссылку');
      expect(current, link);
      await open();
      expect(find.text('Поделиться ссылкой'), findsOneWidget);
      expect(find.text('Скопировать'), findsOneWidget);
      await tap('Заменить ссылку');
      await tap('Отмена');
      expect(creates, 1);
      await tap('Заменить ссылку');
      await tap('Заменить');
      expect(creates, 2);
      expect(current, isNot(link));
      await tap('Отозвать ссылку');
      await tap('Отозвать');
      expect(find.text('Создать ссылку'), findsOneWidget);
      expect(find.text('Скопировать'), findsNothing);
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
