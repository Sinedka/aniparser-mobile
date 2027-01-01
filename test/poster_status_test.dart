import 'dart:async';

import 'package:aniparser_mobile/features/library/poster_statuses.dart';
import 'package:aniparser_mobile/shared/widgets/anime_cover.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  List<Color?> borders(WidgetTester tester) => tester
      .widgetList<DecoratedBox>(find.byType(DecoratedBox))
      .where((box) => box.position == DecorationPosition.foreground)
      .map((box) => (box.decoration as BoxDecoration).border?.top.color)
      .toList();

  testWidgets('one local batch for repeated covers, all status colors', (
    t,
  ) async {
    final requests = <List<int>>[];
    await t.pumpWidget(
      MaterialApp(
        home: PosterStatuses(
          (method, args) async {
            requests.add(args['anime_ids'] as List<int>);
            return [0, 1, 2, 3, 5, 99];
          },
          child: Row(
            children: [
              for (final id in [1, 2, 3, 4, 5, 6, 4])
                SizedBox(width: 44, child: AnimeCover({'anime_id': id})),
              const SizedBox(
                width: 44,
                child: AnimeCover({'anime_id': 7}, showStatus: false),
              ),
            ],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(requests, [
      [1, 2, 3, 4, 5, 6],
    ]);
    expect(borders(t), const [
      null,
      Color(0xff22c55e),
      Color(0xff8b5cf6),
      Color(0xff3b82f6),
      Color(0xffef4444),
      null,
      Color(0xff3b82f6),
    ]);
  });

  testWidgets('old replies cannot overwrite a changed or removed status', (
    t,
  ) async {
    final old = Completer<List<int>>();
    Future<void> show(Future<List<int>> result) async {
      await t.pumpWidget(
        MaterialApp(
          home: PosterStatuses(
            (_, _) => result,
            child: const AnimeCover({'anime_id': 1}),
          ),
        ),
      );
      await t.pump();
    }

    await show(old.future);
    await show(Future.value([3]));
    expect(borders(t), const [Color(0xff3b82f6)]);
    old.complete([5]);
    await t.pump();
    expect(borders(t), const [Color(0xff3b82f6)]);
    await show(Future.value([0]));
    expect(borders(t), [null]);
  });

  test('batch size is bounded and failed requests can be retried', () async {
    final sizes = <int>[];
    final cache = PosterStatuses((_, args) async {
      final size = (args['anime_ids'] as List).length;
      sizes.add(size);
      if (sizes.length == 1) throw StateError('disconnect');
      return List.filled(size, 3);
    }, child: const SizedBox());
    for (var i = 1; i <= 257; i++) {
      cache.lookup(i);
    }
    await Future<void>.delayed(Duration.zero);
    expect(cache.lookup(257).value?.code, 3);
    final retry = cache.lookup(1);
    await Future<void>.delayed(Duration.zero);
    expect(retry.value?.code, 3);
    expect(sizes, [256, 1, 1]);
  });
}
