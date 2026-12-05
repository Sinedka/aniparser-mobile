import 'package:video_player/video_player.dart';

class OpeningClock {
  static const countdown = Duration(seconds: 5);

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
  bool get expired =>
      elapsed.isRunning && timeLeft == Duration.zero && !dismissed;

  Duration get timeLeft {
    final left = countdown - elapsed.elapsed;
    return left.isNegative ? Duration.zero : left;
  }

  double get progress => 1 - timeLeft.inMicroseconds / countdown.inMicroseconds;

  Duration? takeTarget() {
    if (dismissed || !shown) return null;
    cancel();
    return end;
  }

  bool update(
    VideoPlayerValue value,
    bool foreground, {
    bool automatic = true,
  }) {
    final inside =
        !dismissed &&
        start != null &&
        value.position >= start! &&
        value.position < end! &&
        end! <= value.duration;
    if (!inside && shown) cancel();
    if (value.hasError) cancel();
    final canShow =
        inside &&
        foreground &&
        value.isPlaying &&
        !value.isBuffering &&
        !dismissed;
    if (canShow) shown = true;
    if (canShow && automatic) {
      elapsed.start();
    } else {
      elapsed.stop();
    }
    return inside && shown && !dismissed;
  }

  void cancel() {
    dismissed = true;
    elapsed.stop();
  }
}
