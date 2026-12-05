import 'package:aniparser_mobile/features/player/opening_clock.dart';
import 'package:aniparser_mobile/features/player/opening_prompt.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

void main() {
  const active = VideoPlayerValue(
    duration: Duration(seconds: 100),
    position: Duration(seconds: 10),
    isPlaying: true,
    isInitialized: true,
  );
  test('Episode bounds gate the HUD and active playback clock', () {
    for (final data in [
      null,
      {},
      {'time': '0', 'length': '0'},
      {'time': '10', 'length': '200'},
    ]) {
      expect(OpeningClock.from(data).update(active, true), isFalse);
    }
    final clock = OpeningClock.from({'time': '10', 'length': '35'});
    expect(clock.update(active, true), isTrue);
    expect(clock.timeLeft.inMilliseconds, closeTo(5000, 10));
    expect(clock.progress, closeTo(0, 0.01));
    expect(clock.end, const Duration(seconds: 45));
    expect(clock.elapsed.isRunning, isTrue);
    clock.update(active.copyWith(isBuffering: true), true);
    expect(clock.elapsed.isRunning, isFalse);
    clock.update(active.copyWith(isPlaying: false), true);
    expect(clock.elapsed.isRunning, isFalse);
    clock.update(active, false);
    expect(clock.elapsed.isRunning, isFalse);
    clock.cancel();
    expect(clock.update(active, true), isFalse);
  });
  testWidgets('Five active seconds produce exactly one seek destination', (
    t,
  ) async {
    final segment = OpeningClock.from({
      'time': '10',
      'length': '35',
    }, stopwatch: t.binding.clock.stopwatch());
    segment.update(active, true);
    await t.pump(const Duration(seconds: 3));
    expect(segment.timeLeft, const Duration(seconds: 2));
    expect(segment.progress, closeTo(0.6, 0.001));
    segment.update(active.copyWith(isBuffering: true), true);
    await t.pump(const Duration(seconds: 8));
    expect(segment.timeLeft, const Duration(seconds: 2));
    expect(segment.progress, closeTo(0.6, 0.001));
    expect(segment.expired, isFalse);
    segment.update(active, true);
    await t.pump(const Duration(seconds: 2));
    expect(segment.expired, isTrue);
    expect(segment.takeTarget(), const Duration(seconds: 45));
    expect(segment.progress, 1);
    expect(segment.takeTarget(), isNull);
  });
  testWidgets(
    'Opening prompt slides in, fills during playback, and slides out',
    (t) async {
      final clock = OpeningClock.from({
        'time': '10',
        'length': '35',
      }, stopwatch: t.binding.clock.stopwatch());
      clock.update(active, true);
      var visible = true;
      Duration? target;
      late StateSetter refresh;
      await t.pumpWidget(
        MaterialApp(
          home: Material(
            child: Align(
              alignment: Alignment.centerRight,
              child: StatefulBuilder(
                builder: (context, setState) {
                  refresh = setState;
                  return OpeningPrompt(
                    clock: clock,
                    visible: visible,
                    onSkip: () => setState(() {
                      target = clock.takeTarget();
                      visible = false;
                    }),
                    onDismiss: () => setState(() => visible = false),
                  );
                },
              ),
            ),
          ),
        ),
      );

      final prompt = find.byType(OpeningPrompt);
      final bounds = find
          .descendant(of: prompt, matching: find.byType(FractionalTranslation))
          .first;
      final clip = find.descendant(
        of: prompt,
        matching: find.byWidgetPredicate(
          (w) => w is ClipRect && w.clipper != null,
        ),
      );
      double offset() => t.widget<FractionalTranslation>(bounds).translation.dx;
      double fill() {
        final size = t.getSize(clip);
        return t.widget<ClipRect>(clip).clipper!.getClip(size).width /
            size.width;
      }

      final initialOffset = offset();
      await t.pump();
      await t.pump(const Duration(milliseconds: 160));
      expect(offset(), allOf(greaterThan(0), lessThan(initialOffset)));
      await t.pump(const Duration(milliseconds: 1840));
      expect(offset(), 0);
      expect(fill(), closeTo(0.4, 0.02));

      refresh(() => clock.update(active.copyWith(isBuffering: true), true));
      await t.pump();
      await t.pump(const Duration(seconds: 4));
      expect(fill(), closeTo(0.4, 0.02));
      expect(target, isNull);

      refresh(() => clock.update(active, true));
      await t.pump();
      await t.pump();
      await t.pump(const Duration(seconds: 3));
      await t.pump(const Duration(milliseconds: 16));
      expect(target, const Duration(seconds: 45));
      expect(fill(), 1);
      await t.pump();
      await t.pump(const Duration(milliseconds: 160));
      expect(offset(), allOf(greaterThan(0), lessThan(initialOffset)));
      await t.pump(const Duration(milliseconds: 160));
      expect(offset(), initialOffset);
      expect(find.byTooltip('Отменить пропуск').hitTestable(), findsNothing);
    },
  );
  test(
    'Tap, dismissal and leaving the segment are terminal for this episode',
    () {
      OpeningClock start() {
        return OpeningClock.from({'time': '10', 'length': '35'})
          ..update(active, true);
      }

      expect(start().takeTarget(), const Duration(seconds: 45));
      final cancelled = start()..cancel();
      expect(cancelled.takeTarget(), isNull);
      final ended = start()
        ..update(active.copyWith(position: const Duration(seconds: 45)), true);
      expect(ended.update(active, true), isFalse);
      expect(ended.takeTarget(), isNull);
    },
  );
}
