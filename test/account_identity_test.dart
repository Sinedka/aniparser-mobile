import 'package:aniparser_mobile/core/failure_message.dart';
import 'package:aniparser_mobile/features/account/auth_captcha.dart';
import 'package:aniparser_mobile/features/settings/account_settings_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const channel = MethodChannel('aniparser/ipc');

  testWidgets('account email change requests proof and retries CAPTCHA once', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(500, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    var requests = 0;
    var captchaRuns = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      expect(call.method, 'solveCaptcha');
      captchaRuns++;
      return 'synthetic-captcha-token';
    });
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );

    await t.pumpWidget(
      MaterialApp(
        home: AccountSettingsPage((method, args) async {
          switch (method) {
            case 'getAccount':
              return {
                'signed_in': true,
                'status': 'synced',
                'email': 'owner@example.com',
              };
            case 'getIdentityStatus':
              return {
                'email_change_available': true,
                'google_available': true,
                'google_linked': false,
              };
            case 'requestEmailChange':
              expect(args['newEmail'], 'new@example.com');
              expect(args['password'], 'synthetic-password');
              requests++;
              if (requests == 1) {
                expect(args.containsKey('captcha'), isFalse);
                throw const CoreFailure('Human check required', 428);
              }
              expect(args['captcha'], 'synthetic-captcha-token');
              return {'requested': true};
            default:
              fail('Unexpected command $method');
          }
        }, onSignedOut: () => fail('No sign-out before confirmation')),
      ),
    );
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Сменить электронную почту'));
    await t.tap(find.text('Сменить электронную почту'));
    await t.pumpAndSettle();
    final submit = find.widgetWithText(FilledButton, 'Отправить письмо');
    expect(t.widget<FilledButton>(submit).onPressed, isNull);
    await t.enterText(find.byType(TextField).at(0), 'new@example.com');
    await t.enterText(find.byType(TextField).at(1), 'synthetic-password');
    await t.pumpAndSettle();
    await t.tap(submit);
    await t.pumpAndSettle();
    expect(requests, 2);
    expect(captchaRuns, 1);
    expect(find.text('owner@example.com'), findsOneWidget);
    expect(find.textContaining('Если новый адрес доступен'), findsOneWidget);
  });

  testWidgets(
    'Google linking confirms password and preserves current profile',
    (t) async {
      await t.binding.setSurfaceSize(const Size(500, 1000));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final calls = <String>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        expect(call.method, 'openOAuth');
        expect(call.arguments, 'https://accounts.google.com/fake');
        return {'code': 'mock-code', 'state': 'mock-state'};
      });
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await t.pumpWidget(
        MaterialApp(
          home: AccountSettingsPage((method, args) async {
            calls.add(method);
            switch (method) {
              case 'getAccount':
                return {
                  'signed_in': true,
                  'status': 'synced',
                  'email': 'owner@example.com',
                };
              case 'getIdentityStatus':
                return {
                  'email_change_available': true,
                  'google_available': true,
                  'google_linked': false,
                };
              case 'beginGoogleLink':
                return {'url': 'https://accounts.google.com/fake'};
              case 'finishGoogleLink':
                expect(args, {
                  'password': 'synthetic-password',
                  'state': 'mock-state',
                  'code': 'mock-code',
                });
                return {
                  'email_change_available': true,
                  'google_available': true,
                  'google_linked': true,
                };
              default:
                fail('Unexpected command $method');
            }
          }, onSignedOut: () => fail('Linking must not replace profile')),
        ),
      );
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Привязать Google'));
      await t.tap(find.text('Привязать Google'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'synthetic-password');
      await t.pumpAndSettle();
      await t.tap(find.text('Продолжить'));
      await t.pumpAndSettle();
      expect(
        calls,
        containsAllInOrder(['beginGoogleLink', 'finishGoogleLink']),
      );
      expect(find.text('Google привязан'), findsOneWidget);
      expect(find.text('owner@example.com'), findsOneWidget);
    },
  );

  testWidgets('CAPTCHA retry never loops on a second challenge', (t) async {
    var requests = 0;
    var captchaRuns = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      _,
    ) async {
      captchaRuns++;
      return 'synthetic-captcha-token';
    });
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await expectLater(
      authCall(
        (_, args) async {
          requests++;
          throw const CoreFailure('Human check required', 428);
        },
        'register',
        {},
      ),
      throwsA(isA<CoreFailure>()),
    );
    expect(requests, 2);
    expect(captchaRuns, 1);
  });
}
