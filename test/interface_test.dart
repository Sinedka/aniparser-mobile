import 'package:flutter/services.dart';
import 'package:aniparser_mobile/app/app.dart';
import 'package:aniparser_mobile/features/anime/episode_browser.dart';
import 'package:aniparser_mobile/features/downloads/downloads_page.dart';
import 'package:aniparser_mobile/features/search/search_page.dart';
import 'package:aniparser_mobile/shared/widgets/poster_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('catalog layout preserves loaded results and clears search', (
    t,
  ) async {
    final queries = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SearchPage((method, args) async {
            queries.add(args['query']);
            return [
              {'anime_id': 1, 'title': 'Тайтл'},
            ];
          }),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'сериал');
    await t.tap(find.byTooltip('Найти'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Показать сеткой'));
    await t.pumpAndSettle();
    expect(find.byType(PosterCard), findsOneWidget);
    expect(queries, ['', 'сериал']);
    await t.tap(find.byTooltip('Очистить поиск'));
    await t.pumpAndSettle();
    expect(queries, ['', 'сериал', '']);
    expect(find.byTooltip('Очистить поиск'), findsNothing);
  });
  testWidgets('long episode list filters and clears on a narrow phone', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EpisodeBrowser(
            core: (_, _) async => null,
            anime: const {'anime_id': 7},
            sources: [
              {
                'name': 'Kodik',
                'dubbers': [
                  {
                    'name': 'Озвучка',
                    'episodes': [
                      for (int i = 1; i <= 200; i++) {'number': '$i'},
                    ],
                  },
                ],
              },
            ],
            onPlaybackClosed: () {},
          ),
        ),
      ),
    );
    await t.enterText(find.byType(TextField), '168');
    await t.pumpAndSettle();
    expect(find.text('Серия 168').hitTestable(), findsOneWidget);
    expect(find.text('Серия 1'), findsNothing);
    await t.tap(find.byTooltip('Очистить номер'));
    await t.pumpAndSettle();
    expect(find.text('Серия 1').hitTestable(), findsOneWidget);
  });
  testWidgets('download shortcut and drawer open the same screen', (t) async {
    const channel = MethodChannel('aniparser/ipc');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => null,
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await t.pumpWidget(AniParser(core: (_, _) async => []));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Загрузки'));
    await t.pumpAndSettle();
    expect(find.byType(DownloadsPage), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.menu));
    await t.pumpAndSettle();
    await t.tap(find.text('Загрузки'));
    await t.pumpAndSettle();
    expect(find.byType(DownloadsPage), findsOneWidget);
  });

  testWidgets('landscape filter keeps the focused field when keyboard opens', (
    t,
  ) async {
    t.view.physicalSize = const Size(740, 360);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    addTearDown(t.view.resetViewInsets);
    await t.pumpWidget(
      MaterialApp(home: Scaffold(body: SearchPage((_, _) async => []))),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Фильтры'));
    await t.pumpAndSettle();
    final list = find.byType(ListView);
    await t.drag(list, const Offset(0, -2000));
    await t.pumpAndSettle();
    final field = find.widgetWithText(
      TextField,
      'Год выхода до (включительно)',
    );
    await t.enterText(field, '2025');
    t.view.viewInsets = const FakeViewPadding(bottom: 230);
    await t.pumpAndSettle();
    expect(t.testTextInput.isVisible, isTrue);
    expect(find.text('Скрыть клавиатуру').hitTestable(), findsOneWidget);
    await t.tap(find.text('Скрыть клавиатуру'));
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.text('2025'), findsOneWidget);
    expect(find.text('Применить').hitTestable(), findsOneWidget);
  });
}
