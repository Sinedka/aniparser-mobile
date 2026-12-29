import 'package:aniparser_mobile/shared/widgets/effects.dart';
import 'package:aniparser_mobile/shared/widgets/loading_skeleton.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('entrance settles, replays on change and retains the child', (
    t,
  ) async {
    final key = GlobalKey();
    Future<void> show(int revision) => t.pumpWidget(
      MaterialApp(
        home: Center(
          child: Entrance(
            revision: revision,
            offset: const Offset(24, 0),
            child: SizedBox(key: key, width: 100, height: 100),
          ),
        ),
      ),
    );
    await show(0);
    final first = key.currentContext;
    final start = t.getCenter(find.byKey(key));
    await t.pump(const Duration(milliseconds: 100));
    final middle = t.getCenter(find.byKey(key));
    await t.pumpAndSettle();
    final end = t.getCenter(find.byKey(key));
    expect(start.dx, greaterThan(middle.dx));
    expect(middle.dx, greaterThan(end.dx));
    await show(1);
    expect(t.getCenter(find.byKey(key)), start);
    expect(key.currentContext, same(first));
    await t.pumpAndSettle();
    expect(t.getCenter(find.byKey(key)), end);
  });

  testWidgets(
    'reduced motion presents the panel immediately without blur or sheen',
    (t) async {
      const key = ValueKey('panel');
      await t.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Center(
              child: Entrance(
                child: FrostedPanel(
                  child: SizedBox(
                    key: key,
                    width: 120,
                    height: 240,
                    child: PosterSkeleton(),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(
        t.getCenter(find.byKey(key)),
        t.getCenter(find.byType(Center).first),
      );
      expect(
        t.widget<BackdropFilter>(find.byType(BackdropFilter)).enabled,
        isFalse,
      );
      expect(find.byType(ShaderMask), findsNothing);
      expect(
        t
            .widget<Opacity>(
              find
                  .descendant(
                    of: find.byType(Entrance),
                    matching: find.byType(Opacity),
                  )
                  .first,
            )
            .opacity,
        1,
      );
    },
  );
}
