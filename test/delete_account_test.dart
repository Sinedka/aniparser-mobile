import 'package:aniparser_mobile/app/theme.dart';
import 'package:aniparser_mobile/features/account/account_page.dart';
import 'package:aniparser_mobile/core/failure_message.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final oauth in [false, true]) {
    testWidgets(
      'Account removal with confirm and cancellation, OAuth = $oauth',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = const Size(320, 740);
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        var signed = true, attempts = 0, refreshes = 0;
        const channel = MethodChannel('aniparser/ipc');
        t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
          call,
        ) async {
          expect(call.method, 'openOAuth');
          return {'code': 'fixture', 'state': 'state'};
        });
        addTearDown(
          () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          ),
        );
        await t.pumpWidget(
          MaterialApp(
            theme: appTheme,
            home: Scaffold(
              body: AccountPage(
                (method, args) async {
                  if (method == 'getAuthProviders')
                    return {
                      'providers': ['google'],
                    };
                  if (method == 'beginOAuth') {
                    expect(args, {'provider': 'google', 'for_deletion': true});
                    return {'url': 'https://accounts.google.com/'};
                  }
                  if (method == 'deleteAccount') {
                    attempts++;
                    expect(args['email'], 'viewer@example.com');
                    expect(args['confirm'], isTrue);
                    if (oauth) {
                      expect(args['code'], 'fixture');
                      expect(args.containsKey('password'), isFalse);
                    } else {
                      if (attempts == 1)
                        throw const CoreFailure('forbidden', 403);
                      expect(args['password'], 'correct-password');
                    }
                    signed = false;
                  }
                  return {
                    'signed_in': signed,
                    'email': signed ? 'viewer@example.com' : '',
                    'devices': [],
                    'last_sync': 0,
                    'status': 'synced',
                  };
                },
                active: true,
                onProfile: () {
                  refreshes++;
                },
              ),
            ),
          ),
        );
        Future<void> tap(String label) async {
          final target = find.text(label);
          if (target.evaluate().isEmpty)
            await t.scrollUntilVisible(
              target,
              180,
              scrollable: find.byType(Scrollable).first,
            );
          await t.ensureVisible(target);
          await t.pumpAndSettle();
          await t.tap(target);
          await t.pumpAndSettle();
        }

        await t.pumpAndSettle();
        await tap('Удалить аккаунт');
        await t.enterText(find.byType(TextField).first, 'other@example.com');
        await t.pump();
        expect(
          t
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Удалить аккаунт'),
              )
              .onPressed,
          isNull,
        );
        await t.enterText(find.byType(TextField).first, 'viewer@example.com');
        if (oauth) {
          await tap('Google');
        } else {
          await t.enterText(find.byType(TextField).last, 'wrong-password');
        }
        await t.pumpAndSettle();
        await tap('Удалить аккаунт');
        await tap('Отмена');
        expect(attempts, 0);
        await tap('Удалить аккаунт');
        await tap('Удалить навсегда');
        if (!oauth) {
          expect(find.text('Проверьте почту и пароль.'), findsOneWidget);
          await t.enterText(find.byType(TextField).last, 'correct-password');
          await t.pumpAndSettle();
          await tap('Удалить аккаунт');
          await tap('Удалить навсегда');
        }
        expect(find.text('Аккаунт удалён навсегда.'), findsOneWidget);
        expect(refreshes, 1);
        expect(t.takeException(), isNull);
      },
    );
  }
}
