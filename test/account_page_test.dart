import 'package:aniparser_mobile/features/account/account_page.dart';
import 'package:aniparser_mobile/app/app.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Registration waits for email confirmation without opening a profile',
    (t) async {
      await t.binding.setSurfaceSize(const Size(500, 1000));
      addTearDown(() => t.binding.setSurfaceSize(null));
      var profileCalls = 0;
      var requests = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AccountPage(
              (method, args) async {
                if (method == 'getAuthProviders')
                  return {
                    'providers': [],
                    'smtp': true,
                    'require_verified_email': true,
                  };
                if (method == 'register') {
                  expect(args['email'], 'verify@example.com');
                  return {'signed_in': false, 'verification_pending': true};
                }
                if (method == 'requestVerification') {
                  expect(args['email'], 'verify@example.com');
                  requests++;
                }
                return {'signed_in': false};
              },
              active: true,
              onProfile: () => profileCalls++,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Создать аккаунт'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).at(0), 'verify@example.com');
      await t.enterText(find.byType(TextField).at(1), 'testPassword123');
      await t.tap(find.text('Зарегистрироваться'));
      await t.pumpAndSettle();
      expect(
        find.textContaining('Аккаунт создан. Подтвердите почту'),
        findsOneWidget,
      );
      expect(profileCalls, 0);
      await t.tap(find.text('Отправить письмо подтверждения повторно'));
      await t.pumpAndSettle();
      expect(requests, 1);
      expect(profileCalls, 0);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'inactive account timer makes no IPC or social calls and resumes once',
    (t) async {
      final calls = <String>[];
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AccountPage(
              (method, args) async {
                calls.add(method);
                return {'signed_in': true, 'email': 'viewer@example.org'};
              },
              active: true,
              onProfile: () {},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      calls.clear();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await t.pump(const Duration(minutes: 1));
      expect(calls, isEmpty);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(calls, ['getAccount', 'friends']);
      await t.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Account shows received hearts, refreshes and clears them for guests',
    (t) async {
      await t.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => t.binding.setSurfaceSize(null));
      var count = 0;
      var signed = true;
      var loads = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AccountPage(
              (method, args) async {
                if (method == 'friends') {
                  expect(args['action'], 'list');
                  expect(args['section'], 'preview');
                  loads++;
                  return {'hearts': count};
                }
                return {
                  'signed_in': signed,
                  'email': signed ? 'me@example.org' : '',
                  'profile': {'username': 'viewer'},
                };
              },
              active: true,
              onProfile: () {},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.byTooltip('Сердечки на вашем профиле'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      count = 125;
      await t.pump(const Duration(seconds: 30));
      await t.pumpAndSettle();
      expect(find.text('125'), findsOneWidget);
      expect(loads, 2);
      signed = false;
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.favorite_rounded), findsNothing);
      expect(find.text('125'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('Account signs in, syncs, and hides technical device IDs', (
    t,
  ) async {
    final commands = <String>[];
    var signed = false;
    var profiles = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AccountPage(
            (method, args) async {
              commands.add(method);
              if (method == 'login') {
                expect(args['email'], 'viewer@example.com');
                expect(args['merge'], true);
                signed = true;
              }
              return {
                'signed_in': signed,
                'email': signed ? 'viewer@example.com' : '',
                'last_sync': 1700000000,
                'status': 'synced',
                'devices': [
                  {
                    'id': 'private-device-id',
                    'name': 'Linux',
                    'seen': 1700000000,
                    'current': false,
                  },
                ],
              };
            },
            active: true,
            onProfile: () => profiles++,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Войти'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'viewer@example.com');
    await t.enterText(find.byType(TextField).last, 'test-password');
    await t.tap(find.text('Войти'));
    await t.pumpAndSettle();
    expect(find.text('Синхронизировано'), findsOneWidget);
    expect(find.text('Linux'), findsNothing);
    expect(find.text('Устройства'), findsNothing);
    expect(find.text('Удалить аккаунт'), findsNothing);
    expect(find.textContaining('private-device-id'), findsNothing);
    await t.tap(find.text('Синхронизировать сейчас'));
    await t.pumpAndSettle();
    expect(commands, contains('syncNow'));
    expect(find.text('Выйти из аккаунта'), findsNothing);
    expect(profiles, 1);
  });

  testWidgets('Header opens settings and logout restores local profile', (
    t,
  ) async {
    var signed = true;
    await t.pumpWidget(
      AniParser(
        core: (method, args) async {
          if (method == 'logout') signed = false;
          if (method == 'getAccount' || method == 'logout') {
            return {
              'signed_in': signed,
              'email': signed ? 'test@example.com' : '',
            };
          }
          return [];
        },
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Аккаунт'));
    await t.pumpAndSettle();
    expect(find.text('test@example.com'), findsNothing);
    expect(find.text('Выйти из аккаунта'), findsNothing);
    await t.tap(find.byTooltip('Настройки'));
    await t.pumpAndSettle();
    await t.tap(find.text('Аккаунт'));
    await t.pumpAndSettle();
    expect(find.text('test@example.com'), findsOneWidget);
    await t.tap(find.text('Выйти из аккаунта'));
    await t.pumpAndSettle();
    expect(signed, isFalse);
    expect(find.text('Вы вышли из аккаунта.'), findsOneWidget);
    expect(find.text('Удалить аккаунт'), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Локальный профиль'), findsOneWidget);
    expect(find.byTooltip('Настройки'), findsOneWidget);
  });

  testWidgets(
    'Account settings edit the profile without exposing email on the tab',
    (t) async {
      var profile = <String, dynamic>{
        'display_name': 'Саша',
        'username': 'alex',
        'bio': 'Кино',
      };
      await t.pumpWidget(
        AniParser(
          core: (method, args) async {
            if (method == 'updateProfile') profile = args['profile'];
            if (method == 'getAccount' || method == 'updateProfile') {
              return {
                'signed_in': true,
                'email': 'alex@example.org',
                'profile': profile,
              };
            }
            return [];
          },
        ),
      );
      await t.pumpAndSettle();
      for (final target in [
        find.text('Аккаунт'),
        find.byTooltip('Настройки'),
        find.text('Аккаунт'),
      ]) {
        await t.tap(target);
        await t.pumpAndSettle();
      }
      expect(find.text('alex@example.org'), findsOneWidget);
      await t.tap(find.text('Редактировать профиль'));
      await t.pumpAndSettle();
      expect(find.text('Выбрать фото'), findsOneWidget);
      expect(find.text('Кино'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).first, 'Александр');
      await t.scrollUntilVisible(
        find.text('Сохранить'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Сохранить'));
      await t.pumpAndSettle();
      expect(find.text('Александр'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('Александр'), findsOneWidget);
      expect(find.text('alex@example.org'), findsNothing);
    },
  );

  testWidgets('Settings revoke only other sessions', (t) async {
    var revoked = false;
    await t.pumpWidget(
      AniParser(
        core: (method, args) async {
          if (method != 'getAccount' && method != 'revokeDevice') return [];
          if (method == 'revokeDevice') {
            expect(args, {'device': 'private-device-id'});
            revoked = true;
          }
          return {
            'signed_in': true,
            'devices': [
              {'name': 'Android', 'current': true},
              if (!revoked)
                {'name': 'Linux', 'current': false, 'id': 'private-device-id'},
            ],
          };
        },
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.menu));
    await t.pumpAndSettle();
    await t.tap(find.text('Настройки'));
    await t.pumpAndSettle();
    await t.tap(find.text('Аккаунт'));
    await t.pumpAndSettle();
    expect(find.text('Удалить аккаунт'), findsOneWidget);
    expect(find.text('Linux'), findsOneWidget);
    expect(find.textContaining('private-device-id'), findsNothing);
    await t.tap(find.byTooltip('Отвязать устройство'));
    await t.pumpAndSettle();
    expect(revoked, isTrue);
    expect(find.text('Linux'), findsNothing);
    expect(find.textContaining('Это устройство'), findsOneWidget);
    expect(find.byTooltip('Отвязать устройство'), findsNothing);
  });
}
