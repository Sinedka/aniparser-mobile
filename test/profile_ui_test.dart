import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:aniparser_mobile/app/theme.dart';
import 'package:aniparser_mobile/features/account/account_page.dart';
import 'package:aniparser_mobile/core/failure_message.dart';

void main() {
  final font = Platform.environment['ANI_TEST_FONT'];
  if (font != null) {
    setUpAll(() async {
      for (final (family, path) in [
        ('Roboto', font),
        ('MaterialIcons', Platform.environment['ANI_TEST_ICONS']!),
      ]) {
        final loader = FontLoader(family)
          ..addFont(
            Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
          );
        await loader.load();
      }
    });
  }
  for (final width in [320, 390]) {
    testWidgets('Account and profile editor at $width px', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width.toDouble(), 844);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final boundary = GlobalKey();
      Future<void> capture(String name) async {
        if (font == null) return;
        await t.runAsync(() async {
          final layer =
              boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await layer.toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          File('out/$name-$width.png')
              .writeAsBytesSync(data!.buffer.asUint8List());
          image.dispose();
        });
      }

      var signed = false;
      var attempt = 0;
      var profile = <String, dynamic>{
        'display_name': 'Александр',
        'username': 'alex_viewer',
        'avatar': '',
        'revision': 1,
      };
      await t.pumpWidget(
        RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: appTheme,
            home: Scaffold(
              body: SafeArea(
                child: AccountPage(
                  (method, args) async {
                    if (method == 'getAuthProviders')
                      return {
                        'providers': ['google', 'github'],
                        'smtp': true,
                      };
                    if (method == 'login') signed = true;
                    if (method == 'updateProfile') {
                      if (attempt++ == 0)
                        throw const CoreFailure('conflict', 409);
                      profile = args['profile'];
                    }
                    return {
                      'signed_in': signed,
                      'email': signed ? 'alex@example.org' : '',
                      'profile': signed ? profile : <String, dynamic>{},
                      'status': 'synced',
                      'smtp': true,
                      'verified': false,
                      'last_sync': 1700000000,
                      'devices': [
                        {
                          'current': true,
                          'name': 'Android',
                          'seen': 1700000000,
                        },
                        {'current': false, 'name': 'Linux', 'seen': 1699999900},
                      ],
                    };
                  },
                  active: true,
                  onProfile: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Продолжить с Google'), findsOneWidget);
      expect(find.text('Продолжить с GitHub'), findsOneWidget);
      await capture('guest');
      await t.tap(find.text('Продолжить с Google'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Перенести библиотеку?'), findsOneWidget);
      await capture('merge');
      await t.tapAt(const Offset(2, 2));
      await t.pumpAndSettle();
      await t.tap(find.text('Создать аккаунт'));
      await t.pumpAndSettle();
      expect(find.text('Регистрация'), findsOneWidget);
      await capture('signup');
      await t.tap(find.byTooltip('Закрыть'));
      await t.pumpAndSettle();
      await t.tap(find.text('Войти'));
      await t.pumpAndSettle();
      await capture('login');
      await t.ensureVisible(find.text('Войти'));
      await t.tap(find.text('Войти'));
      await t.pumpAndSettle();
      await capture('profile');
      await t.tap(find.byTooltip('Редактировать профиль'));
      await t.pumpAndSettle();
      await capture('editor');
      await t.enterText(find.byType(TextFormField).at(1), '@');
      await t.ensureVisible(find.text('Сохранить'));
      await t.pumpAndSettle();
      await t.tap(find.text('Сохранить'));
      await t.pumpAndSettle();
      expect(find.textContaining('Используйте латинские'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).at(1), 'viewer_2');
      await t.ensureVisible(find.text('Сохранить'));
      await t.pumpAndSettle();
      await t.tap(find.text('Сохранить'));
      await t.pumpAndSettle();
      expect(find.text('Это имя пользователя уже занято.'), findsOneWidget);
      await t.enterText(find.byType(TextFormField).at(1), 'viewer_3');
      const about = 'Люблю аниме 🌸\nСмотрю с друзьями';
      await t.enterText(find.byType(TextFormField).at(2), '  $about  ');
      await t.ensureVisible(find.text('Сохранить'));
      await t.pumpAndSettle();
      await t.tap(find.text('Сохранить'));
      await t.pumpAndSettle();
      expect(find.text('@viewer_3'), findsOneWidget);
      expect(find.text(about), findsOneWidget);
      await t.tap(find.byTooltip('Редактировать профиль'));
      await t.pumpAndSettle();
      expect(find.text(about), findsOneWidget);
      await t.enterText(find.byType(TextFormField).at(2), '');
      await t.ensureVisible(find.text('Сохранить'));
      await t.pumpAndSettle();
      await t.tap(find.text('Сохранить'));
      await t.pumpAndSettle();
      expect(profile['bio'], '');
      expect(find.text(about), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
