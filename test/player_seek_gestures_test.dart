import 'package:aniparser_mobile/features/player/player_seek_gestures.dart';
import 'package:aniparser_mobile/features/player/player_timeline.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

void main() {
  testWidgets(
    'Timeline shows the tap target while the controller is buffering',
    (tester) async {
      final controller =
          VideoPlayerController.networkUrl(
              Uri.parse('https://example.test/video'),
            )
            ..value = VideoPlayerValue(
              isInitialized: true,
              isBuffering: true,
              duration: const Duration(seconds: 100),
              position: const Duration(seconds: 20),
              buffered: [
                DurationRange(Duration.zero, const Duration(seconds: 35)),
              ],
            );

      Future<void> show(Duration? pending) => tester.pumpWidget(
        MaterialApp(home: PlayerTimeline(controller, pendingPosition: pending)),
      );
      double? played() => tester
          .widget<LinearProgressIndicator>(
            find.byType(LinearProgressIndicator).last,
          )
          .value;

      await show(null);
      expect(find.text('0:20'), findsOneWidget);
      expect(played(), 0.2);
      await show(const Duration(seconds: 50));
      expect(find.text('0:50'), findsOneWidget);
      expect(played(), 0.5);
      expect(controller.value.position, const Duration(seconds: 20));
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator).first,
            )
            .value,
        0.35,
      );
      await show(null);
      expect(played(), 0.2);
      await tester.pumpWidget(const SizedBox());
      await controller.dispose();
    },
  );

  testWidgets('Each tap after the first adds a seek step in the same burst', (
    tester,
  ) async {
    final controller =
        VideoPlayerController.networkUrl(
            Uri.parse('https://example.test/video'),
          )
          ..value = const VideoPlayerValue(
            isInitialized: true,
            duration: Duration(minutes: 8),
            position: Duration(minutes: 2),
          );
    final targets = <Duration>[];
    var singleTaps = 0;
    var step = 10;
    late StateSetter update;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return PlayerSeekGestures(
              controller: controller,
              stepSeconds: step,
              onSeek: targets.add,
              onSingleTap: () => singleTaps++,
            );
          },
        ),
      ),
    );

    Future<void> tap(double x) async {
      await tester.tapAt(Offset(x, 300));
      await tester.pump(const Duration(milliseconds: 100));
    }

    await tap(700);
    expect(targets, isEmpty);
    for (final total in [10, 20, 30, 40, 50, 60]) {
      await tap(700);
      expect(targets.last, Duration(seconds: 120 + total));
      final label = find.text('+$total с');
      expect(label, findsOneWidget);
      expect(tester.getCenter(label).dx, greaterThan(400));
    }
    expect(targets, hasLength(6));
    final backing = find
        .ancestor(of: find.text('+60 с'), matching: find.byType(DecoratedBox))
        .first;
    final decoration =
        tester.widget<DecoratedBox>(backing).decoration as BoxDecoration;
    expect(decoration.color, Colors.black54);
    expect(
      find.descendant(
        of: backing,
        matching: find.byType(TweenAnimationBuilder<double>),
      ),
      findsNothing,
    );
    expect(tester.getSize(backing).width, lessThan(200));
    expect(tester.getSize(backing).height, lessThan(140));
    await tester.pump(const Duration(milliseconds: 750));
    expect(singleTaps, 0);
    expect(
      tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity).last).opacity,
      0,
    );

    update(() => step = 15);
    await tester.pump();
    await tap(100);
    expect(targets, hasLength(6));
    await tap(100);
    await tap(100);
    expect(targets.sublist(6), [
      const Duration(seconds: 105),
      const Duration(seconds: 90),
    ]);
    final label = find.text('−30 с');
    expect(label, findsOneWidget);
    expect(tester.getCenter(label).dx, lessThan(400));

    await tester.pump(const Duration(milliseconds: 750));
    await tap(700);
    await tester.pump(const Duration(milliseconds: 350));
    expect(singleTaps, 1);
    expect(targets, hasLength(8));

    await tester.pumpWidget(const SizedBox());
    await controller.dispose();
  });
}
