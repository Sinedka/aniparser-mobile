import 'package:aniparser_mobile/features/player/episode_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Episode controls stay separate and loading replaces play or pause',
    (tester) async {
      Future<void> show({
        bool playing = true,
        bool loading = false,
        bool navigation = true,
      }) => tester.pumpWidget(
        MaterialApp(
          home: EpisodeControls(
            isPlaying: playing,
            isLoading: loading,
            showEpisodeNavigation: navigation,
            onPrevious: null,
            onPlayPause: () {},
            onNext: () {},
          ),
        ),
      );

      await show();
      final previous = find.byTooltip('Предыдущая серия');
      final next = find.byTooltip('Следующая серия');
      final pause = find.byTooltip('Пауза');
      final center = tester.getCenter(pause);
      expect(tester.getRect(pause).left - tester.getRect(previous).right, 32);
      expect(tester.getRect(next).left - tester.getRect(pause).right, 32);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Material &&
              w.shape == const CircleBorder() &&
              w.color == playerControlBackground,
        ),
        findsNWidgets(3),
      );

      await show(loading: true);
      expect(pause, findsNothing);
      expect(next, findsOneWidget);
      final spinner = find.byType(CircularProgressIndicator);
      expect(tester.getCenter(spinner), center);

      await show(loading: true, navigation: false);
      expect(previous, findsNothing);
      expect(next, findsNothing);
      expect(tester.getCenter(spinner), center);

      await show(playing: false);
      expect(spinner, findsNothing);
      expect(tester.getCenter(find.byTooltip('Воспроизвести')), center);
    },
  );
}
