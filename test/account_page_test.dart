import 'package:aniparser_mobile/features/account/account_page.dart';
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
              if (method == 'logout') signed = false;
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
    expect(find.text('Linux'), findsOneWidget);
    expect(find.textContaining('private-device-id'), findsNothing);
    await t.tap(find.text('Синхронизировать сейчас'));
    await t.pumpAndSettle();
    expect(commands.last, 'syncNow');
    await t.tap(find.byTooltip('Завершить сеанс'));
    await t.pumpAndSettle();
    expect(commands.last, 'revokeDevice');
    await t.ensureVisible(find.text('Выйти из аккаунта'));
    await t.tap(find.text('Выйти из аккаунта'));
    await t.pumpAndSettle();
    expect(profiles, 2);
    expect(find.text('Локальный профиль'), findsOneWidget);
  });
}
