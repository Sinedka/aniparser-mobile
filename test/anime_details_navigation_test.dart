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

  testWidgets('Details colors release pills and overlays source ratings', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 760);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    Finder pill(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate(
        (widget) => widget is Material && widget.shape is StadiumBorder,
      ),
    );
    Color? pillColor(String label) =>
        tester.widget<Material>(pill(label)).color;

    final statusColors = <Color?>{};
    for (final (alias, label) in [
      ('released', 'Вышел'),
      ('ongoing', 'Онгоинг'),
      ('announcement', 'Анонс'),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: AnimeDetailsPage(
            (_, _) async => {
              'anime_id': 7,
              'title': 'Тайтл',
              'type': {'name': 'Сериал'},
              'year': 2024,
              'anime_status': {'alias': alias},
              'save_data': {'episode': '1'},
              'genres': [
                {'title': 'Фантастика'},
              ],
              'rating': {
                'average': 8.2,
                'kp_rating': 7.8,
                'myanimelist_rating': 8.5,
                'anidub_rating': 0,
              },
            },
            7,
            key: ValueKey(alias),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(pill('Сериал')).dy,
        tester.getTopLeft(pill('2024')).dy,
      );
      expect(
        tester.getTopLeft(pill('Сериал')).dx,
        lessThan(tester.getTopLeft(pill('2024')).dx),
      );
      expect(
        tester.getTopLeft(pill(label)).dy,
        greaterThan(tester.getBottomLeft(pill('2024')).dy),
      );
      expect(pillColor('Сериал'), pillColor('2024'));
      expect(pillColor('8.2'), isNot(pillColor(label)));
      statusColors.add(pillColor(label));
    }
    expect(statusColors, hasLength(3));
    expect(statusColors, isNot(contains(pillColor('2024'))));
    expect(find.text('Я.Аниме 8.2'), findsNothing);
    final playButton = find.widgetWithText(FilledButton, 'Продолжить просмотр');
    final playRect = tester.getRect(playButton);
    final genreRect = tester.getRect(pill('Фантастика'));
    expect(genreRect.top, greaterThan(playRect.bottom));

    await tester.tap(pill('8.2'));
    await tester.pumpAndSettle();
    expect(pill('Я.Аниме 8.2').hitTestable(), findsOneWidget);
    expect(pill('Кинопоиск 7.8'), findsOneWidget);
    expect(pill('MyAnimeList 8.5'), findsOneWidget);
    expect(find.textContaining('AniDub'), findsNothing);
    expect(tester.getRect(playButton), playRect);
    expect(tester.getRect(pill('Фантастика')), genreRect);
    expect(
      tester.getTopLeft(pill('Я.Аниме 8.2')).dy,
      greaterThan(tester.getBottomLeft(pill('8.2')).dy),
    );

    await tester.tap(pill('8.2'));
    await tester.pumpAndSettle();
    expect(find.text('Кинопоиск 7.8'), findsNothing);

    await tester.tap(pill('8.2'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(AnimeCover).hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Кинопоиск 7.8'), findsNothing);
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
          expect(method, isNot('anilibria'));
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
              for (final name in ['AniLibria', 'Aksor Player', 'AKSOR'])
                {
                  'name': name,
                  'dubbers': [
                    {
                      'name': 'Студия',
                      'episodes': [
                        {'number': '1', 'iframe_url': 'https://example.org/1'},
                      ],
                    },
                  ],
                },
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
    for (final text in ['Сериал', '2023']) {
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
    expect(
      tester.widget<DropdownButton<int>>(dropdowns.first).items,
      hasLength(1),
    );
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
