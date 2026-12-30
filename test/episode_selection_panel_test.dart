import 'package:aniparser_mobile/features/player/episode_selection_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('A long list opens with the selected episode at screen center', (
    tester,
  ) async {
    int? chosenEpisode;
    Future<void> open(int selected) => tester.pumpWidget(
      MaterialApp(
        home: EpisodeSelectionPanel(
          header: const ListTile(title: Text('Серии')),
          shortcuts: const [
            ListTile(title: Text('Плеер')),
            ListTile(title: Text('Озвучка')),
          ],
          labels: [for (var index = 1; index <= 50; index++) 'Серия $index'],
          selected: selected,
          onSelect: (index) => chosenEpisode = index,
        ),
      ),
    );

    void expectCentered(String label) {
      final item = find.text(label).hitTestable();
      expect(tester.getCenter(item).dy, closeTo(300, 2));
      expect(
        tester.widget<ListTile>(find.widgetWithText(ListTile, label)).selected,
        isTrue,
      );
    }

    await open(24);
    expect(find.byType(ListView), findsOneWidget);
    expect(find.text('Плеер').hitTestable(), findsOneWidget);
    expect(find.text('Озвучка').hitTestable(), findsOneWidget);
    expectCentered('Серия 25');
    await tester.tap(find.text('Серия 26').hitTestable());
    expect(chosenEpisode, 25);

    await tester.drag(find.byType(ListView), const Offset(0, -235));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await open(24);
    expectCentered('Серия 25');

    await open(0);
    expect(find.text('Серия 1').hitTestable(), findsOneWidget);
    expect(
      tester.widget<ListView>(find.byType(ListView)).controller!.offset,
      0,
    );
    expect(tester.getTopLeft(find.text('Серия 1')).dy, lessThan(200));
    await open(49);
    expect(find.text('Серия 50').hitTestable(), findsOneWidget);
    final position = tester
        .widget<ListView>(find.byType(ListView))
        .controller!
        .position;
    expect(position.pixels, position.maxScrollExtent);
    expect(tester.getTopLeft(find.text('Серия 50')).dy, greaterThan(500));
  });

  testWidgets(
    'A short list begins at the top even when the last item is selected',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: EpisodeSelectionPanel(
            header: const ListTile(title: Text('Озвучка')),
            labels: const ['Первая', 'Вторая', 'Третья'],
            selected: 2,
            onSelect: (_) {},
          ),
        ),
      );

      final list = tester.widget<ListView>(find.byType(ListView));
      expect(list.controller!.offset, 0);
      expect(list.padding, EdgeInsets.zero);
      expect(find.text('Первая').hitTestable(), findsOneWidget);
      expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'Третья'))
            .selected,
        isTrue,
      );
    },
  );
}
