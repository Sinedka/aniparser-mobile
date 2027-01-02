import 'package:aniparser_mobile/app/theme.dart';
import 'package:aniparser_mobile/core/core_api.dart';
import 'package:aniparser_mobile/features/account/account_page.dart';
import 'package:aniparser_mobile/features/account/friends_page.dart';
import 'package:aniparser_mobile/features/account/profile_editor.dart';
import 'package:aniparser_mobile/features/lists/list_detail.dart';
import 'package:aniparser_mobile/features/lists/list_editor.dart';
import 'package:aniparser_mobile/features/lists/lists_page.dart';
import 'package:aniparser_mobile/features/search/catalog_filter_sheet.dart';
import 'package:aniparser_mobile/features/settings/account_settings_page.dart';
import 'package:aniparser_mobile/shared/widgets/adaptive_form_dialog.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const listId = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
const profileId = '0123456789abcdef0123456789abcdef';
const title = 'Длинное название аниме для проверки отображения';

Future<void> mount(WidgetTester t, Widget page, double scale) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(320, 690);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  addTearDown(t.view.resetViewInsets);
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  await t.pumpWidget(MaterialApp(theme: appTheme, home: page));
  await t.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester t, Finder f) async {
  if (f.evaluate().isEmpty) {
    await t.scrollUntilVisible(
      f,
      250,
      scrollable: find.byType(Scrollable).first,
    );
  } else {
    await t.ensureVisible(f);
  }
  await t.pumpAndSettle();
  expect(f.hitTestable(), findsOneWidget);
  await t.tap(f);
  await t.pumpAndSettle();
}

Finder inDialog(Finder f) =>
    find.descendant(of: find.byType(AdaptiveFormDialog), matching: f);

void notClipped(WidgetTester t, String label) {
  final paragraphs = find.byType(RichText).evaluate().where((e) {
    final object = e.renderObject;
    return object is RenderParagraph && object.text.toPlainText() == label;
  }).toList();
  expect(paragraphs, isNotEmpty, reason: label);
  for (final element in paragraphs) {
    expect(
      (element.renderObject! as RenderParagraph).didExceedMaxLines,
      isFalse,
      reason: label,
    );
  }
}

Future<void> rotateWithKeyboard(WidgetTester t) async {
  t.view.physicalSize = const Size(690, 320);
  t.view.viewInsets = const FakeViewPadding(bottom: 190);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<dynamic> mockCore(String method, RecordData args) async {
  switch (method) {
    case 'getAccount':
      return {
        'signed_in': true,
        'status': 'synced',
        'email': 'viewer@example.com',
      };
    case 'getIdentityStatus':
      return {
        'email_change_available': true,
        'google_available': true,
        'google_linked': false,
      };
    case 'friends':
      if (args['action'] == 'profile') {
        return {
          'state': 'none',
          'username': 'viewer',
          'display_name': 'Viewer',
        };
      }
      return {'people': [], 'suggestions': [], 'profile_id': profileId};
    case 'animeLists':
      return {
        'lists': [],
        'list': {
          'list_id': listId,
          'title': 'Тест',
          'kind': 'list',
          'audience': 'all',
          'description': '',
          'author': 'Автор',
          'username': 'author',
        },
        'items': [],
      };
    default:
      return {};
  }
}

void main() {
  for (final scale in [1.0, 1.3, 1.7]) {
    testWidgets(
      'Email form wraps fields and preserves values at scale $scale',
      (t) async {
        RecordData? requested;
        await mount(
          t,
          AccountSettingsPage((m, a) async {
            if (m == 'requestEmailChange') {
              requested = {...a};
              return {'requested': true};
            }
            return mockCore(m, a);
          }, onSignedOut: () {}),
          scale,
        );
        await tapVisible(t, find.text('Сменить электронную почту'));
        final fields = inDialog(find.byType(TextField));
        notClipped(t, 'Текущий пароль AniParser');
        expect(
          t.getTopLeft(fields.at(1)).dy - t.getBottomLeft(fields.at(0)).dy,
          greaterThan(8),
        );
        await t.enterText(fields.at(0), 'new@example.com');
        await t.ensureVisible(fields.at(1));
        await t.enterText(fields.at(1), 'test-password');
        await rotateWithKeyboard(t);
        expect(
          t.widget<TextField>(fields.at(0)).controller!.text,
          'new@example.com',
        );
        expect(
          t.widget<TextField>(fields.at(1)).controller!.text,
          'test-password',
        );
        await tapVisible(t, inDialog(find.text('Отправить письмо')));
        expect(requested, {
          'newEmail': 'new@example.com',
          'password': 'test-password',
        });
        expect(t.takeException(), isNull);
      },
    );

    testWidgets('Google password label remains readable at scale $scale', (
      t,
    ) async {
      await mount(t, AccountSettingsPage(mockCore, onSignedOut: () {}), scale);
      await tapVisible(t, find.text('Привязать Google'));
      notClipped(t, 'Текущий пароль AniParser');
      await rotateWithKeyboard(t);
      await tapVisible(t, inDialog(find.text('Отмена')));
      expect(find.byType(AdaptiveFormDialog), findsNothing);
    });

    testWidgets(
      'List link button reachable above landscape IME at scale $scale',
      (t) async {
        await mount(t, ListsPage(mockCore), scale);
        await tapVisible(t, find.byTooltip('Открыть по ссылке'));
        await t.enterText(inDialog(find.byType(TextField)), listId);
        await rotateWithKeyboard(t);
        await tapVisible(t, inDialog(find.text('Открыть')));
        t.view.resetViewInsets();
        await t.pumpAndSettle();
        expect(find.byType(ListDetail), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );

    testWidgets('List note keeps full help and saves text at scale $scale', (
      t,
    ) async {
      await mount(
        t,
        ListEditor(mockCore, add: {'anime_id': 5, 'title': title}),
        scale,
      );
      expect(t.takeException(), isNull);
      final note = find.text('Добавить описание');
      await t.scrollUntilVisible(
        note,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tapVisible(t, note);
      notClipped(t, 'Описание в списке');
      notClipped(
        t,
        'Оставьте поле пустым, чтобы показать описание аниме из каталога.',
      );
      await t.enterText(inDialog(find.byType(TextFormField)), 'Новая заметка');
      await rotateWithKeyboard(t);
      await tapVisible(t, inDialog(find.text('Готово')));
      t.view.resetViewInsets();
      t.view.physicalSize = const Size(320, 690);
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.text('Новая заметка'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Новая заметка'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('Friends link label and cancel accessible at scale $scale', (
      t,
    ) async {
      await mount(t, FriendsPage(mockCore), scale);
      await tapVisible(t, find.text('Открыть профиль по ссылке'));
      notClipped(t, 'Ссылка на профиль');
      await t.enterText(
        inDialog(find.byType(TextField)),
        'https://aniparser.site/profile/#$profileId',
      );
      await rotateWithKeyboard(t);
      await tapVisible(t, inDialog(find.text('Посмотреть')));
      expect(find.byType(AdaptiveFormDialog), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('Profile, guest, and filter captions wrap at scale $scale', (
      t,
    ) async {
      await mount(t, ProfileEditor(mockCore, {}), scale);
      notClipped(t, 'Отображаемое имя');
      await t.scrollUntilVisible(
        find.text('От 3 до 24 символов · a–z, 0–9 и _'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      notClipped(t, 'От 3 до 24 символов · a–z, 0–9 и _');
      await t.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: Scaffold(
            body: AccountPage(
              (m, a) async => m == 'getAccount' ? {'signed_in': false} : {},
              active: true,
              onProfile: () {},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      notClipped(t, 'Локальный профиль');
      notClipped(t, 'История и списки на этом устройстве');
      await t.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: Scaffold(
            body: CatalogFilterSheet({}, loadGenres: () async => {}),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.byKey(const ValueKey('catalog-year-limit')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      notClipped(t, 'Год выхода до (включительно)');
      expect(t.takeException(), isNull);
    });
  }
}
