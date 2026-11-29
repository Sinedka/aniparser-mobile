import 'package:video_player/video_player.dart';

class OpeningClock {
  OpeningClock.from(dynamic data, {Stopwatch? stopwatch})
    : elapsed = stopwatch ?? Stopwatch() {
    final startSeconds = double.tryParse('${data?['time']}');
    final length = double.tryParse('${data?['length']}');
    if (startSeconds != null &&
        length != null &&
        startSeconds >= 0 &&
        length > 0 &&
        (startSeconds + length).isFinite &&
        startSeconds + length < 86400) {
      start = Duration(milliseconds: (startSeconds * 1000).round());
      end = Duration(milliseconds: ((startSeconds + length) * 1000).round());
    }
  }
  Duration? start, end;
  bool dismissed = false;
  bool shown = false;
  final Stopwatch elapsed;
  bool get expired => elapsed.isRunning && remaining == 0 && !dismissed;
  Duration? takeTarget() {
    if (dismissed || !shown) return null;
    cancel();
    return end;
  }

  int get remaining => (5 - elapsed.elapsed.inSeconds).clamp(0, 5);
  bool update(VideoPlayerValue value, bool foreground) {
    final inside =
        !dismissed &&
        start != null &&
        value.position >= start! &&
        value.position < end! &&
        end! <= value.duration;
    if (!inside && shown) cancel();
    if (value.hasError) cancel();
    if (inside &&
        foreground &&
        value.isPlaying &&
        !value.isBuffering &&
        !dismissed) {
      shown = true;
      elapsed.start();
    } else {
      elapsed.stop();
      if (!inside) elapsed.reset();
    }
    return inside && shown && !dismissed;
  }

  void cancel() {
    dismissed = true;
    elapsed.stop();
  }
}
