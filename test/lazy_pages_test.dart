import 'dart:async';

import 'package:aniparser_mobile/core/core_api.dart';
import 'package:aniparser_mobile/features/library/library_page.dart';
import 'package:aniparser_mobile/features/search/catalog_filter_sheet.dart';
import 'package:aniparser_mobile/features/search/search_page.dart';
import 'package:aniparser_mobile/shared/widgets/anime_summary_card.dart';
import 'package:aniparser_mobile/shared/widgets/loading_skeleton.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Library shows cached rows while refreshing and replaces them', (
    t,
  ) async {
    final fresh = Completer<List<dynamic>>();
    final offsets = <int>[];
    Future<dynamic> core(
      String method,
      RecordData args, {
      CachedResult? onCached,
    }) async {
      expect(method, 'collection');
      offsets.add(args['offset'] as int);
      onCached!(List.generate(50, (i) => {'anime_id': i, 'title': 'Кеш $i'}));
      return fresh.future;
    }

    await t.pumpWidget(
      MaterialApp(home: Scaffold(body: LibraryPage(core, 'history'))),
    );
    await t.pump();
    expect(find.text('Кеш 0'), findsOneWidget);
    expect(offsets, [0]);

    fresh.complete([
      {'anime_id': 0, 'title': 'Обновлённый тайтл'},
    ]);
    await t.pumpAndSettle();
    expect(find.text('Кеш 0'), findsNothing);
    expect(find.text('Обновлённый тайтл'), findsOneWidget);
    expect(find.byType(RowSkeleton), findsNothing);
    expect(offsets, [0]);
  });

  testWidgets('Library cards open and swiping left removes from one list', (
    t,
  ) async {
    final changes = <RecordData>[];
    var inHistory = true;
    var failRemoval = true;
    final item = {
      'anime_id': 7,
      'anime': {
        'title': 'Тайтл из списка',
        'type': {'name': 'Сериал'},
        'year': 2024,
      },
      'save_data': {'episode': '3', 'time': 360},
    };
    await t.pumpWidget(
      MaterialApp(
        routes: {
          '/anime/7': (_) => const Scaffold(body: Text('Карточка аниме')),
        },
        home: Scaffold(
          body: LibraryPage((method, args) async {
            if (method == 'change') {
              changes.add(args);
              if (failRemoval) throw StateError('Ошибка записи');
              inHistory = false;
              return true;
            }
            expect(method, 'collection');
            return args['collection'] == 'favorites' || inHistory ? [item] : [];
          }, 'history'),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(AnimeSummaryCard), findsOneWidget);
    expect(find.text('Сериал · 2024'), findsOneWidget);
    expect(find.text('Серия 3 · 6 мин'), findsOneWidget);

    await t.tap(find.text('Тайтл из списка'));
    await t.pumpAndSettle();
    expect(find.text('Карточка аниме'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();

    final row = find.byKey(const ValueKey(('history', 7)));
    await t.drag(row, const Offset(500, 0));
    await t.pumpAndSettle();
    expect(changes, isEmpty);

    await t.drag(row, const Offset(-500, 0));
    await t.pumpAndSettle();
    expect(changes, [
      {'collection': 'history', 'id': 7, 'add': false},
    ]);
    expect(find.text('Тайтл из списка'), findsOneWidget);
    expect(find.textContaining('Не удалось убрать аниме'), findsOneWidget);

    failRemoval = false;
    await t.drag(row, const Offset(-500, 0));
    await t.pumpAndSettle();
    expect(changes, [
      {'collection': 'history', 'id': 7, 'add': false},
      {'collection': 'history', 'id': 7, 'add': false},
    ]);
    expect(find.text('Пока пусто'), findsOneWidget);

    await t.tap(find.text('Избранное'));
    await t.pumpAndSettle();
    expect(find.text('Тайтл из списка'), findsOneWidget);
  });

  testWidgets('Search appends near the end and retries the failed offset', (
    t,
  ) async {
    final offsets = <int>[];
    final first = Completer<List<dynamic>>();
    final second = Completer<List<dynamic>>();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SearchPage((method, args) async {
            expect(method, 'search');
            if (args['query'] == '') return [];
            expect(args['query'], 'аниме');
            offsets.add(args['offset'] as int);
            if (offsets.length == 1) return first.future;
            if (offsets.length == 2) return second.future;
            return [
              {'anime_id': 49, 'title': 'Дубль'},
              {'anime_id': 50, 'title': 'Последний'},
            ];
          }),
        ),
      ),
    );
    await t.enterText(find.byType(TextField), 'аниме');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pump();
    expect(find.byType(RowSkeleton), findsWidgets);
    first.complete(
      List.generate(50, (i) => {'anime_id': i, 'title': 'Тайтл $i'}),
    );
    await t.pumpAndSettle();
    expect(offsets, [0]);
    final list = find.byType(ListView);
    final position = t
        .state<ScrollableState>(
          find.descendant(of: list, matching: find.byType(Scrollable)),
        )
        .position;
    position.jumpTo(position.maxScrollExtent);
    await t.pumpAndSettle();
    expect(offsets, [0, 50]);
    expect(find.text('Тайтл 49'), findsOneWidget);
    expect(find.byType(RowSkeleton), findsOneWidget);
    second.completeError(StateError('Ошибка сети'));
    await t.pumpAndSettle();
    expect(find.text('Тайтл 49'), findsOneWidget);
    await t.drag(list, const Offset(0, -180));
    await t.pumpAndSettle();
    await t.tap(find.text('Повторить'));
    await t.pumpAndSettle();
    position.jumpTo(position.maxScrollExtent);
    await t.pumpAndSettle();
    expect(offsets, [0, 50, 50]);
    expect(find.text('Тайтл 49'), findsOneWidget);
    expect(find.text('Последний'), findsOneWidget);
    expect(find.text('Дубль'), findsNothing);
    expect(find.byType(RowSkeleton), findsNothing);
  });

  testWidgets('Search cards show release details and open the anime', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        routes: {
          '/anime/7': (_) => const Scaffold(body: Text('Карточка аниме')),
        },
        home: Scaffold(
          body: SearchPage(
            (_, _) async => [
              {
                'anime_id': 7,
                'title': 'Тайтл',
                'type': {'name': 'Сериал'},
                'year': 2024,
                'anime_status': {'title': 'Онгоинг'},
                'rating': {'average': 8.56},
                'views': 401000,
              },
              {
                'anime_id': 8,
                'title': 'Фильм',
                'type': {'name': 'Полнометражка'},
                'year': 2020,
                'anime_status': {'title': 'Вышел'},
                'views': 1250000,
              },
            ],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();

    expect(find.text('Сериал · 2024 · Онгоинг'), findsOneWidget);
    expect(find.text('Полнометражка · 2020 · Вышел'), findsOneWidget);
    expect(find.textContaining('8.56', findRichText: true), findsOneWidget);
    expect(find.textContaining('401 тыс.', findRichText: true), findsOneWidget);
    expect(find.textContaining('1,3 млн', findRichText: true), findsOneWidget);
    await t.tap(find.text('Тайтл'));
    await t.pumpAndSettle();
    expect(find.text('Карточка аниме'), findsOneWidget);
  });

  testWidgets('Catalog exclusions follow the core cursor past an empty page', (
    t,
  ) async {
    final offsets = <int>[];
    final exclusions = <Object?>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SearchPage((method, args) async {
            if (method == 'search' || method == 'genres') return [];
            expect(method, 'searchPage');
            exclusions.add(args['exclude_collections']);
            final offset = args['offset'] as int;
            offsets.add(offset);
            return offset == 0
                ? {'results': [], 'next_offset': 50}
                : {
                    'results': [
                      {'anime_id': 9, 'title': 'Ещё не просмотрено'},
                    ],
                    'next_offset': null,
                  };
          }),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Фильтры'));
    await t.pumpAndSettle();
    final sheet = find.byType(CatalogFilterSheet);
    final list = find.descendant(of: sheet, matching: find.byType(ListView));
    final scroll = find
        .descendant(of: list, matching: find.byType(Scrollable))
        .first;
    await t.scrollUntilVisible(
      find.text('Скрыть из моих списков'),
      200,
      scrollable: scroll,
    );
    await t.scrollUntilVisible(
      find.widgetWithText(FilterChip, 'Смотрю'),
      100,
      scrollable: scroll,
    );
    await t.tap(find.widgetWithText(FilterChip, 'Смотрю'));
    await t.scrollUntilVisible(
      find.widgetWithText(FilterChip, 'Просмотрено'),
      100,
      scrollable: scroll,
    );
    await t.tap(find.widgetWithText(FilterChip, 'Просмотрено'));
    await t.tap(find.text('Применить'));
    await t.pumpAndSettle();
    expect(offsets, [0, 50]);
    expect(exclusions, [
      ['watching', 'completed'],
      ['watching', 'completed'],
    ]);
    expect(find.text('Ещё не просмотрено'), findsOneWidget);
  });

  testWidgets('Catalog loads genres and applies their IDs to a title search', (
    t,
  ) async {
    var genreLoads = 0;
    final searches = <RecordData>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SearchPage((method, args) async {
            if (method == 'genres') {
              if (++genreLoads == 1) throw StateError('Ошибка сети');
              return [
                {'title': 'Музыка', 'value': 12},
                {'title': 'Мистика', 'value': 48},
              ];
            }
            expect(method, 'search');
            searches.add(args);
            return [];
          }),
        ),
      ),
    );
    await t.enterText(find.byType(TextField), 'аниме');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();

    final sheet = find.byType(CatalogFilterSheet);
    final scroll = find
        .descendant(of: sheet, matching: find.byType(Scrollable))
        .first;
    Future<void> openFilters() async {
      await t.tap(find.byTooltip('Фильтры'));
      await t.pumpAndSettle();
    }

    await openFilters();
    await t.tap(find.text('Жанры'));
    await t.pumpAndSettle();
    final retry = find.widgetWithText(TextButton, 'Повторить');
    await t.scrollUntilVisible(retry, 150, scrollable: scroll);
    expect(find.text('Не удалось загрузить жанры'), findsOneWidget);
    await t.tap(retry);
    await t.pumpAndSettle();
    final music = find.widgetWithText(FilterChip, 'Музыка');
    final mystery = find.widgetWithText(FilterChip, 'Мистика');
    await t.scrollUntilVisible(music, 100, scrollable: scroll);
    await t.tap(music);
    final genreField = find.widgetWithText(TextField, 'Найти жанр');
    await t.enterText(genreField, 'мист');
    await t.pumpAndSettle();
    expect(music, findsNothing);
    await t.tap(mystery);
    await t.tap(find.text('Применить'));
    await t.pumpAndSettle();
    expect(searches.last, {
      'query': 'аниме',
      'genres': ['12', '48'],
      'offset': 0,
    });

    await openFilters();
    await t.scrollUntilVisible(music, 150, scrollable: scroll);
    expect(t.widget<FilterChip>(music).selected, isTrue);
    expect(genreLoads, 2);
    await t.tap(find.text('Сбросить'));
    await t.tap(find.text('Применить'));
    await t.pumpAndSettle();
    expect(searches.last, {'query': 'аниме', 'offset': 0});
  });

  testWidgets('Late library response cannot replace the selected collection', (
    t,
  ) async {
    final history = Completer<List<dynamic>>();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LibraryPage((method, args) async {
            expect(method, 'collection');
            expect(args['offset'], 0);
            if (args['collection'] == 'history') return history.future;
            return [
              {
                'anime_id': 2,
                'anime': {'title': 'Избранный тайтл'},
              },
            ];
          }, 'history'),
        ),
      ),
    );
    await t.tap(find.text('Избранное'));
    await t.pumpAndSettle();
    history.complete([
      {'anime_id': 1, 'title': 'Старый ответ'},
    ]);
    await t.pumpAndSettle();
    expect(find.text('Избранный тайтл'), findsOneWidget);
    expect(find.text('Старый ответ'), findsNothing);
  });
}
