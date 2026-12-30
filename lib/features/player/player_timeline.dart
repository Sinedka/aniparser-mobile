import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../app/theme.dart';
import 'playback_tools.dart';

double scrubDivisor(double rise) => rise >= 112
    ? 10
    : rise >= 56
    ? 4
    : 1;

class PlayerTimeline extends StatefulWidget {
  const PlayerTimeline(
    this.controller, {
    super.key,
    this.pendingPosition,
    this.onScrub,
    this.onScrubEnd,
    this.onSeek,
    this.chapters = const [],
    this.remaining = false,
    this.onToggleTime,
  });
  final VideoPlayerController controller;
  final Duration? pendingPosition;
  final VoidCallback? onScrub, onScrubEnd, onToggleTime;
  final ValueChanged<Duration>? onSeek;
  final List<Chapter> chapters;
  final bool remaining;
  @override
  State<PlayerTimeline> createState() => _TimelineState();
}

class _TimelineState extends State<PlayerTimeline> {
  int? pointer;
  double startY = 0, fraction = 0, divisor = 1;

  Duration get target => widget.controller.value.duration * fraction;

  void finish(int id, bool commit) {
    if (id != pointer) return;
    final position = target;
    setState(() {
      pointer = null;
    });
    if (commit) widget.onSeek?.call(position);
    widget.onScrubEnd?.call();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    final inset = math.max(12.0, math.max(insets.left, insets.right));
    final value = widget.controller.value;
    final position = pointer != null
        ? target
        : widget.pendingPosition ?? value.position;
    final duration = value.duration.inMilliseconds;
    final buffered = value.buffered.fold(
      0,
      (end, range) => math.max(end, range.end.inMilliseconds),
    );
    double ratio(int ms) => duration <= 0 ? 0 : (ms / duration).clamp(0, 1);
    const colors = VideoProgressColors(playedColor: green);
    const style = TextStyle(
      color: Colors.white,
      fontSize: 16,
      fontWeight: FontWeight.w500,
      fontFeatures: [FontFeature.tabularFigures()],
    );
    final chapter = widget.chapters
        .where((c) => position >= c.start && position < c.end)
        .firstOrNull;
    return Align(
      alignment: Alignment.bottomCenter,
      child: SafeArea(
        left: false,
        top: false,
        right: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(inset, 0, inset, 20),
          child: Row(
            children: [
              Text(clockLabel(position), style: style),
              const SizedBox(width: 12),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final width = box.maxWidth;
                    return Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (e) {
                        if (pointer != null || duration <= 0 || width <= 0)
                          return;
                        widget.onScrub?.call();
                        setState(() {
                          pointer = e.pointer;
                          startY = e.position.dy;
                          divisor = 1;
                          fraction = (e.localPosition.dx / width).clamp(0, 1);
                        });
                      },
                      onPointerMove: (e) {
                        if (pointer != e.pointer || width <= 0) return;
                        setState(() {
                          divisor = scrubDivisor(startY - e.position.dy);
                          fraction = (fraction + e.delta.dx / width / divisor)
                              .clamp(0, 1);
                        });
                      },
                      onPointerUp: (e) => finish(e.pointer, true),
                      onPointerCancel: (e) => finish(e.pointer, false),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            LinearProgressIndicator(
                              value: ratio(buffered),
                              color: colors.bufferedColor,
                              backgroundColor: colors.backgroundColor,
                              borderRadius: BorderRadius.circular(4),
                              minHeight: 6,
                            ),
                            LinearProgressIndicator(
                              value: ratio(position.inMilliseconds),
                              color: green,
                              backgroundColor: Colors.transparent,
                              borderRadius: BorderRadius.circular(4),
                              minHeight: 6,
                            ),
                            for (final c in widget.chapters)
                              Positioned(
                                left: width * ratio(c.start.inMilliseconds),
                                width:
                                    width *
                                    ratio((c.end - c.start).inMilliseconds),
                                top: 0,
                                bottom: 0,
                                child: Semantics(
                                  label: '${c.label} ${clockLabel(c.start)}',
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(2),
                                      color: c.label == 'Опенинг'
                                          ? Colors.white70
                                          : Colors.white38,
                                      border: const Border.symmetric(
                                        vertical: BorderSide(
                                          color: Colors.black54,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (pointer != null) ...[
                              Positioned(
                                left: width * fraction - 6,
                                top: -3,
                                child: const CircleAvatar(
                                  radius: 6,
                                  backgroundColor: green,
                                ),
                              ),
                              Positioned(
                                bottom: 22,
                                left: (width * fraction - 80).clamp(
                                  -40.0,
                                  math.max(-40.0, width - 120),
                                ),
                                width: 160,
                                child: IgnorePointer(
                                  child: Material(
                                    color: Colors.black87,
                                    borderRadius: BorderRadius.circular(12),
                                    clipBehavior: Clip.antiAlias,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.all(6),
                                          child: Text(
                                            [
                                              if (chapter != null)
                                                chapter.label,
                                              clockLabel(position),
                                              if (divisor > 1)
                                                '1/${divisor.toInt()}',
                                            ].join(' · '),
                                            textAlign: TextAlign.center,
                                            style: style.copyWith(fontSize: 13),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onToggleTime,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    widget.remaining
                        ? '−${clockLabel(value.duration - position)}'
                        : clockLabel(value.duration),
                    style: style,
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
