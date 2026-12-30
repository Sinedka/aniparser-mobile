import 'dart:async';

import 'package:aniparser_mobile/features/player/playback_tools.dart';
import 'package:aniparser_mobile/features/player/player_timeline.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

void main() {
  test('Chapter markers ignore invalid values and clip the ending', () {
    expect(
      chaptersOf({
        'opening': {'time': 'NaN', 'length': 10},
        'ending': {'time': '280', 'length': '40'},
      }, const Duration(minutes: 5)),
      [
        (
          start: const Duration(seconds: 280),
          end: const Duration(minutes: 5),
          label: 'Эндинг',
        ),
      ],
    );
    expect(
      chaptersOf({
        'opening': {'time': -2, 'length': 10},
        'ending': {},
      }, const Duration(minutes: 1)),
      isEmpty,
    );
  });
  test('Only transient playback failures are retried', () {
    expect(recoverablePlaybackError(TimeoutException('connection')), isTrue);
    expect(
      recoverablePlaybackError('ERROR_CODE_IO_NETWORK_CONNECTION_FAILED'),
      isTrue,
    );
    expect(recoverablePlaybackError('ERROR_CODE_DECODING_FAILED'), isFalse);
  });
  testWidgets(
    'Fine scrubbing is relative, commits once, and cancels without seeking',
    (tester) async {
      final controller =
          VideoPlayerController.networkUrl(Uri.parse('https://example.test/1'))
            ..value = const VideoPlayerValue(
              duration: Duration(seconds: 200),
              isInitialized: true,
            );
      final seeks = <Duration>[];
      await tester.pumpWidget(
        MaterialApp(home: PlayerTimeline(controller, onSeek: seeks.add)),
      );
      final bar = tester.getRect(find.byType(LinearProgressIndicator).first);
      final gesture = await tester.startGesture(bar.center);
      await gesture.moveBy(const Offset(0, -120));
      await gesture.moveBy(Offset(bar.width / 2, 0));
      await tester.pump();
      expect(find.textContaining('1/10'), findsOneWidget);
      expect(seeks, isEmpty);
      await gesture.up();
      await tester.pump();
      expect(seeks.single.inSeconds, 110);
      final cancelled = await tester.startGesture(bar.center);
      await cancelled.cancel();
      await tester.pump();
      expect(seeks, hasLength(1));
      await tester.pumpWidget(const SizedBox());
      await controller.dispose();
    },
  );
}
