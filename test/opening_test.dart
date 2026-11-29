import 'package:aniparser_mobile/features/player/opening_clock.dart';
import 'package:flutter_test/flutter_test.dart';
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
    expect(clock.remaining, 5);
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
    expect(segment.remaining, 2);
    segment.update(active.copyWith(isBuffering: true), true);
    await t.pump(const Duration(seconds: 8));
    expect(segment.remaining, 2);
    expect(segment.expired, isFalse);
    segment.update(active, true);
    await t.pump(const Duration(seconds: 2));
    expect(segment.expired, isTrue);
    expect(segment.takeTarget(), const Duration(seconds: 45));
    expect(segment.takeTarget(), isNull);
  });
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
