import 'package:aniparser_mobile/features/account/account_page.dart';
import 'package:aniparser_mobile/app/app.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
    expect(commands.last, 'syncNow');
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
    expect(find.text('test@example.com'), findsOneWidget);
    expect(find.text('Выйти из аккаунта'), findsNothing);
    await t.tap(find.byTooltip('Настройки'));
    await t.pumpAndSettle();
    await t.tap(find.text('Аккаунт'));
    await t.pumpAndSettle();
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
