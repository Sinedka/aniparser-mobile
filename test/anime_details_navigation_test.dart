import 'package:aniparser_mobile/features/anime/anime_details_page.dart';
import 'package:aniparser_mobile/features/player/player_page.dart';
import 'package:aniparser_mobile/shared/widgets/anime_cover.dart';
import 'package:aniparser_mobile/shared/widgets/anime_summary_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Details toggles the heart and can clear a watch status', (
    tester,
  ) async {
    var status = 0;
    var favorite = false;
    final changes = <(String, bool)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: AnimeDetailsPage((method, args) async {
          if (method == 'change') {
            final collection = args['collection'] as String;
            final add = args['add'] as bool;
            changes.add((collection, add));
            if (collection == 'favorites') {
              favorite = add;
            } else {
              expect(collection, 'watching');
              status = add ? 2 : 0;
            }
            return true;
          }
          return {
            'anime_id': 7,
            'title': 'Тайтл',
            'status': status,
            'favorite': favorite,
          };
        }, 7),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Не смотрел').hitTestable(), findsOneWidget);

    await tester.tap(find.byTooltip('В избранное'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite_rounded), findsOneWidget);
    await tester.tap(find.byTooltip('Убрать из избранного'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);

    await tester.tap(find.text('Не смотрел').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Смотрю').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Смотрю').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Смотрю').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Не смотрел').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Не смотрел').hitTestable(), findsOneWidget);
    expect(changes, [
      ('favorites', true),
      ('favorites', false),
      ('watching', true),
      ('watching', false),
    ]);
  });

  testWidgets('Details swipes to playable episodes and shared viewing cards', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (_) async => null,
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    const playerSettings = MethodChannel('aniparser/player_settings');
    messenger.setMockMethodCallHandler(playerSettings, (_) async => {});
    addTearDown(() => messenger.setMockMethodCallHandler(playerSettings, null));
    final streamRequests = <Object?>[];
    await tester.pumpWidget(
      MaterialApp(
        routes: {
          '/anime/8': (_) =>
              Scaffold(appBar: AppBar(), body: const Text('Следующий тайтл')),
        },
        home: AnimeDetailsPage((method, args) async {
          if (method == 'streams') {
            streamRequests.add(args['iframe']);
            return [];
          }
          if (method == 'anilibria') return {'episodes': []};
          return {
            'anime_id': 7,
            'title': 'Текущий тайтл',
            'description': 'Описание тайтла',
            'type': {'name': 'Сериал'},
            'year': 2023,
            'genres': [
              {'title': 'Фантастика'},
            ],
            'remote_ids': {'anilibria_alias': 'example'},
            'players': [
              {'name': 'Пустой плеер', 'dubbers': []},
              {
                'name': 'Доступный плеер',
                'dubbers': [
                  {
                    'name': 'Пустая озвучка',
                    'episodes': [
                      {'number': '2', 'iframe_url': ''},
                    ],
                  },
                  {
                    'name': 'Первая озвучка',
                    'episodes': [
                      {'number': '1', 'iframe_url': 'https://example.test/1'},
                    ],
                  },
                  {
                    'name': 'Вторая озвучка',
                    'episodes': [
                      {'number': '3', 'iframe_url': 'https://example.test/3'},
                    ],
                  },
                ],
              },
            ],
            'viewing_order': [
              {'anime_id': 7, 'title': 'Текущий тайтл'},
              {
                'anime_id': 8,
                'title': 'Продолжение',
                'type': {'name': 'Полнометражка'},
                'year': 2024,
                'anime_status': {'title': 'Вышел'},
              },
            ],
          };
        }, 7),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Описание тайтла').hitTestable(), findsOneWidget);
    final poster = tester.getRect(find.byType(AnimeCover).hitTestable());
    for (final text in ['Сериал · 2023', 'Фантастика']) {
      final info = tester.getRect(find.text(text).hitTestable());
      expect(info.left, greaterThan(poster.right));
      expect(info.top, lessThan(poster.bottom));
    }

    final tabs = find.byType(TabBarView);
    await tester.drag(tabs, const Offset(600, 0));
    await tester.pumpAndSettle();
    expect(find.byType(AnimeSummaryCard).hitTestable(), findsNWidgets(2));
    expect(
      find.text('Полнометражка · 2024 · Вышел').hitTestable(),
      findsOneWidget,
    );
    await tester.tap(find.text('Текущий тайтл').hitTestable());
    await tester.pumpAndSettle();
    expect(find.byType(AnimeSummaryCard).hitTestable(), findsNWidgets(2));
    await tester.tap(find.text('Продолжение').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Следующий тайтл'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Описание'));
    await tester.pumpAndSettle();
    await tester.drag(tabs, const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Доступный плеер'), findsOneWidget);
    expect(find.text('Пустой плеер'), findsNothing);
    expect(find.text('Пустая озвучка'), findsNothing);
    expect(find.text('AniLibria'), findsNothing);
    expect(find.text('Серия 1'), findsOneWidget);
    final dropdowns = find.byType(DropdownButton<int>);
    expect(dropdowns, findsNWidgets(2));
    await tester.tap(dropdowns.last);
    await tester.pumpAndSettle();
    expect(find.text('Пустая озвучка'), findsNothing);
    await tester.tap(find.text('Вторая озвучка').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Серия 1'), findsNothing);
    expect(find.text('Серия 3'), findsOneWidget);
    await tester.tap(find.text('Серия 3'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.byType(PlayerPage), findsOneWidget);
    expect(streamRequests, ['https://example.test/3']);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  });
}
