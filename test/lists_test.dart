import 'package:aniparser_mobile/features/lists/list_detail.dart';
import 'package:aniparser_mobile/shared/widgets/anime_cover.dart';
import 'package:aniparser_mobile/features/lists/list_editor.dart';
import 'package:aniparser_mobile/features/lists/lists_page.dart';
import 'package:aniparser_mobile/features/lists/list_api.dart';
import 'package:aniparser_mobile/app/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const id = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
  const code = 'ZYXWVUTSRQPONMLKJIHGFEDCBA';
  const item = {'anime_id': 5, 'title': 'Небо', 'note': 'Только в подборке'};
  const entry = {
    'list_id': id,
    'kind': 'top',
    'title': 'Зима',
    'description': 'Мои открытия',
    'size': 1,
    'score': 0,
    'author': 'Аня',
    'profile_id': '0123456789abcdef0123456789abcdef',
    'username': 'anya',
    'mine': false,
    'audience': 'all',
  };
  testWidgets('Shelf, sorting, votes, author and private link', (t) async {
    final votes = <int>[];
    var sort = '', key = '';
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: Scaffold(
          body: ListsPage((method, args) async {
            if (method == 'details')
              return {'description': 'Описание из каталога'};
            if (method == 'friends') {
              expect(args['profile_id'], entry['profile_id']);
              return {
                'username': 'anya',
                'display_name': 'Аня',
                'state': 'none',
                'hearts': 4,
              };
            }
            expect(method, 'animeLists');
            if (args['action'] == 'feed') {
              sort = args['sort'];
              return {
                'lists': [entry],
              };
            }
            key = args['code'];
            if (args['action'] == 'vote') votes.add(args['vote']);
            return {
              'list': entry,
              'items': [item],
              'vote': votes.lastOrNull ?? 0,
            };
          }, shelf: true),
        ),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await t.tap(f);
      await t.pumpAndSettle();
    }

    expect(sort, 'new');
    await tap(find.text('Все'));
    await tap(find.text('По оценкам'));
    expect(sort, 'score');
    await tap(find.text('Зима'));
    expect(find.text('Аня'), findsOneWidget);
    expect(find.textContaining('Автор ·'), findsNothing);
    await tap(find.text('Аня'));
    expect(find.text('Добавить в друзья'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Только в подборке'), findsOneWidget);
    expect(find.text('Описание из каталога'), findsNothing);
    expect(find.text('#1'), findsOneWidget);
    await tap(find.byTooltip('Голос за'));
    await tap(find.byTooltip('Голос против'));
    await tap(find.byTooltip('Снять голос'));
    expect(votes, [1, -1, 0]);
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(find.byTooltip('Открыть по ссылке'));
    await t.enterText(find.byType(TextField), '$listBase$id.$code');
    await t.pumpAndSettle();
    await tap(find.text('Открыть'));
    expect(key, code);
  });
  testWidgets(
    'Retry creation with the same operation until the draft changes',
    (t) async {
      final ids = <String>[];
      await t.pumpWidget(
        MaterialApp(
          theme: appTheme,
          home: ListEditor((method, args) async {
            if (args['action'] == 'save') {
              ids.add(args['operation_id'] as String);
              throw StateError('lost response');
            }
            return {};
          }),
        ),
      );
      Future<void> save() async {
        await t.tap(find.byTooltip('Сохранить'));
        await t.pumpAndSettle();
      }

      await t.enterText(find.byType(TextField).first, 'Первый');
      await save();
      await save();
      await t.enterText(find.byType(TextField).first, 'Второй');
      await save();
      expect(ids, hasLength(3));
      expect(ids.first, matches(RegExp(r'^[a-f0-9]{32}$')));
      expect(ids[1], ids.first);
      expect(ids[2], isNot(ids.first));
    },
  );
  testWidgets('Create an ordinary list with a note on a narrow phone', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    Map<String, dynamic>? saved;
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: ListsPage((method, args) async {
          if (method == 'search') return [item];
          if (method == 'details') return item;
          if (args['action'] == 'mine') return {'lists': []};
          saved = args;
          return {
            'list': {...entry, ...args, 'mine': true},
            'items': args['items'],
            'vote': 0,
          };
        }, mine: true),
      ),
    );
    await t.pumpAndSettle();
    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap(find.text('Создать подборку'));
    await tap(find.text('Список'));
    await t.enterText(find.byType(TextField).first, 'Классика');
    await t.enterText(find.byType(TextField).at(1), 'Заметки');
    await tap(find.textContaining('Добавить аниме'));
    await t.enterText(find.byType(TextField), 'Небо');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    await tap(find.widgetWithText(ListTile, 'Небо'));
    await tap(find.text('Добавить описание'));
    await t.enterText(find.byType(TextFormField), 'Финал');
    await tap(find.text('Готово'));
    await tap(find.byTooltip('Сохранить'));
    expect(saved!['kind'], 'list');
    expect(saved!['audience'], 'none');
    expect(saved!['items'][0]['note'], 'Финал');
    expect(find.text('Финал'), findsOneWidget);
    expect(find.text('Только для меня'), findsOneWidget);
    expect(find.byTooltip('Поделиться'), findsNothing);
    expect(find.byTooltip('Голос за'), findsNothing);
    expect(t.takeException(), isNull);
  });
  testWidgets('Top order and notes survive an edit', (t) async {
    await t.binding.setSurfaceSize(const Size(390, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    Map<String, dynamic>? saved;
    await t.pumpWidget(
      MaterialApp(
        theme: appTheme,
        home: ListEditor(
          (method, args) async {
            saved = args;
            throw Exception('Keep draft for retry');
          },
          data: const {
            'list': {...entry, 'revision': 7},
            'items': [
              item,
              {'anime_id': 8, 'title': 'Море', 'note': 'Вода'},
            ],
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.drag_handle), findsNWidgets(2));
    final list = t.widget<ReorderableListView>(
      find.byType(ReorderableListView),
    );
    list.onReorderItem!(0, 1);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Сохранить'));
    await t.pumpAndSettle();
    expect(saved!['revision'], 7);
    expect(saved!['items'][0]['title'], 'Море');
    expect(saved!['items'][1]['note'], 'Только в подборке');
    expect(find.text('Море'), findsOneWidget);
  });
  testWidgets(
    'List shows expandable catalog text, poster and metadata on a narrow phone',
    (t) async {
      await t.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final summary = 'Здесь начинается история. ' * 20;
      final requests = <int>[];
      await t.pumpWidget(
        MaterialApp(
          theme: appTheme,
          routes: {'/anime/5': (_) => const Scaffold(body: Text('Открыто'))},
          home: ListDetail(
            (method, args) async {
              expect(method, 'details');
              requests.add(args['id']);
              if (args['id'] == 6) throw Exception('Unavailable');
              return {
                'year': 2024,
                'type': {'name': 'Сериал'},
                'rating': {'average': 8.6},
                'genres': [
                  {'title': 'Драма'},
                ],
                'description': summary,
              };
            },
            id,
            initial: {
              'list': {...entry, 'kind': 'list'},
              'items': [
                {...item, 'note': '  '},
                {...item, 'anime_id': 6, 'title': 'Море'},
                for (var i = 7; i < 60; i++)
                  {...item, 'anime_id': i, 'note': ''},
              ],
            },
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(requests.length, lessThan(10));
      expect(find.byType(AnimeCover), findsWidgets);
      expect(find.text('Сериал · 2024'), findsOneWidget);
      expect(find.text('Драма'), findsOneWidget);
      expect(find.text('8.6'), findsOneWidget);
      expect(find.text('#1'), findsNothing);
      expect(find.text('Только в подборке'), findsOneWidget);
      expect(t.widget<Text>(find.text(summary.trim()).first).maxLines, 4);
      await t.tap(find.text('Читать полностью').first);
      await t.pumpAndSettle();
      expect(t.widget<Text>(find.text(summary.trim()).first).maxLines, isNull);
      await t.tap(find.text('Небо').first);
      await t.pumpAndSettle();
      expect(find.text('Открыто'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
