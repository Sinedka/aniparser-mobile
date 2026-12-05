import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import 'opening_clock.dart';

class OpeningPrompt extends StatelessWidget {
  const OpeningPrompt({
    super.key,
    required this.clock,
    required this.visible,
    required this.onSkip,
    required this.onDismiss,
  });

  final OpeningClock clock;
  final bool visible;
  final VoidCallback onSkip, onDismiss;

  @override
  Widget build(BuildContext context) {
    final running = visible && clock.elapsed.isRunning;
    Widget label(Color color) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: Text(
        'Пропустить опенинг',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: visible ? 1 : 0),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeInOutCubic,
      builder: (context, amount, child) => FractionalTranslation(
        translation: Offset(1.2 * (1 - amount), 0),
        child: Opacity(opacity: amount, child: child),
      ),
      child: IgnorePointer(
        ignoring: !visible,
        child: ExcludeSemantics(
          excluding: !visible,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Material(
                  color: panel,
                  shape: const StadiumBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onSkip,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: kMinInteractiveDimension,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          label(Colors.white),
                          Positioned.fill(
                            child: ExcludeSemantics(
                              child: TweenAnimationBuilder<double>(
                                key: ObjectKey(clock),
                                tween: Tween(
                                  begin: clock.progress,
                                  end: running ? 1 : clock.progress,
                                ),
                                duration: running
                                    ? clock.timeLeft
                                    : Duration.zero,
                                onEnd: () {
                                  if (!visible || !clock.expired) return;
                                  WidgetsBinding.instance.addPostFrameCallback((
                                    _,
                                  ) {
                                    if (clock.expired) onSkip();
                                  });
                                },
                                builder: (context, progress, child) => ClipRect(
                                  clipper: _OpeningFillClipper(progress),
                                  child: child,
                                ),
                                child: ColoredBox(
                                  color: green,
                                  child: Center(child: label(Colors.black)),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: green,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: SizedBox.square(
                  dimension: kMinInteractiveDimension,
                  child: IconButton(
                    color: Colors.black,
                    tooltip: 'Отменить пропуск',
                    onPressed: onDismiss,
                    icon: const Icon(Icons.close),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OpeningFillClipper extends CustomClipper<Rect> {
  const _OpeningFillClipper(this.progress);

  final double progress;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTWH(0, 0, size.width * progress, size.height);

  @override
  bool shouldReclip(_OpeningFillClipper oldClipper) =>
      progress != oldClipper.progress;
}
