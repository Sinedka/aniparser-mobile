import 'dart:async';

import 'package:aniparser_mobile/app/app.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Anime details update during the opening transition', (t) async {
    final details = Completer<Map<String, dynamic>>();
    await t.pumpWidget(
      AniParser(
        core: (method, args) async {
          if (method == 'details') return details.future;
          if (method == 'search')
            return [
              {'anime_id': 7, 'title': 'Тайтл'},
            ];
          return [];
        },
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Тайтл'));
    await t.pump();
    details.complete({'anime_id': 7, 'title': 'Карточка', 'players': []});
    await t.pump(const Duration(milliseconds: 50));
    await t.pump();
    final route = ModalRoute.of(t.element(find.text('Карточка')))!;
    expect(route.animation!.status, AnimationStatus.forward);
    expect(route.allowSnapshotting, isFalse);
    await t.pumpAndSettle();
  });

  testWidgets('Home shelves navigate and retain horizontal scroll', (t) async {
    final items = List.generate(
      16,
      (i) => {
        'anime_id': i + 1,
        'title': 'Тайтл $i',
        'episodes': {'aired': 2, 'count': 12},
      },
    );
    await t.pumpWidget(AniParser(core: (method, args) async => items));
    await t.pumpAndSettle();
    final shelf = find.byKey(const PageStorageKey('Продолжить просмотр'));
    double offset() => t
        .state<ScrollableState>(
          find.descendant(of: shelf, matching: find.byType(Scrollable)).first,
        )
        .position
        .pixels;
    await t.drag(shelf, const Offset(-450, 0));
    await t.pumpAndSettle();
    final saved = offset();
    expect(saved, greaterThan(0));
    await t.tap(find.text('Все').first);
    await t.pumpAndSettle();
    expect(
      t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'История')).selected,
      isTrue,
    );
    expect(
      ModalRoute.of(t.element(find.text('История')))?.settings.name,
      '/library?tab=history',
    );
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(offset(), saved);
    await t.tap(find.text('Все').last);
    await t.pumpAndSettle();
    expect(find.text('Расписание'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('Аккаунт'));
    await t.pumpAndSettle();
    expect(find.text('В процессе'), findsOneWidget);
    await t.tap(find.text('Главная'));
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.menu));
    await t.pumpAndSettle();
    await t.tap(find.text('Настройки'));
    await t.pumpAndSettle();
    expect(find.text('О приложении'), findsOneWidget);
  });

  testWidgets('AniParser header scrolls with the feed and stays on its tab', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(400, 420));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      AniParser(
        core: (method, args) async => [
          {'anime_id': 7, 'title': 'Тайтл'},
        ],
      ),
    );
    await t.pumpAndSettle();

    final title = find.text('AniParser').hitTestable();
    final menu = find.byIcon(Icons.menu).hitTestable();
    expect(title, findsOneWidget);
    expect(menu, findsOneWidget);
    expect(
      t
          .widget<SliverAppBar>(find.byType(SliverAppBar))
          .forceMaterialTransparency,
      isTrue,
    );

    await t.drag(find.text('Продолжить просмотр'), const Offset(0, -180));
    await t.pumpAndSettle();
    expect(title, findsNothing);
    expect(menu, findsNothing);

    await t.drag(
      find.byKey(const PageStorageKey('home')),
      const Offset(0, 360),
    );
    await t.pumpAndSettle();
    expect(title, findsOneWidget);
    expect(menu, findsOneWidget);

    for (final tab in ['Поиск', 'Моё', 'Аккаунт']) {
      await t.tap(find.text(tab));
      await t.pumpAndSettle();
      expect(title, findsNothing);
      expect(menu, findsNothing);
    }
  });

  testWidgets('Catalog loads on entry and searches on submit', (t) async {
    final requests = <Map<String, dynamic>>[];
    await t.pumpWidget(
      AniParser(
        core: (method, args) async {
          if (method == 'search' && args.containsKey('query')) {
            requests.add(args);
            if (args['query'] == '') {
              return [
                {'anime_id': 9, 'title': 'Из каталога'},
              ];
            }
          }
          return [];
        },
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Поиск'));
    await t.pumpAndSettle();
    expect(requests, [
      {'query': '', 'offset': 0},
    ]);
    expect(find.text('Из каталога'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'на');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(find.text('Нужно минимум 3 символа'), findsOneWidget);
    expect(requests, hasLength(1));
    await t.enterText(find.byType(TextField), 'наруто');
    await t.pump(const Duration(seconds: 1));
    expect(requests, hasLength(1));
    expect(find.text('Нужно минимум 3 символа'), findsNothing);
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(requests.last['query'], 'наруто');
    await t.tap(find.byTooltip('Фильтры'));
    await t.pumpAndSettle();
    await t.tap(find.text('Год'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilterChip, 'Сериал'));
    await t.tap(find.text('Применить'));
    await t.pumpAndSettle();
    expect(requests.last, {
      'query': 'наруто',
      'offset': 0,
      'sort': 'year',
      'types': ['tv'],
    });

    await t.tap(find.byTooltip('Фильтры'));
    await t.pumpAndSettle();
    await t.tap(find.text('Сбросить'));
    await t.tap(find.text('Применить'));
    await t.pumpAndSettle();
    expect(requests.last, {'query': 'наруто', 'offset': 0});

    await t.enterText(find.byType(TextField), '');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect(requests.last, {'query': '', 'offset': 0});
    expect(find.text('Из каталога'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Онгоинги'), findsOneWidget);
  });
}
