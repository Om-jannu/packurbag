import 'dart:async';

/// Waits between chat polls. Short while people are talking, longer while
/// the chat is quiet, to save data and battery.
const chatPollDelays = [
  Duration(seconds: 4),
  Duration(seconds: 8),
  Duration(seconds: 15),
  Duration(seconds: 30),
];

/// Runs the chat screen's polling. Each poll is scheduled only after the
/// previous one finishes, so a slow network never stacks requests up. A poll
/// that brings new messages (or a [reset] after sending) goes back to the
/// shortest wait; a quiet one steps up to the next, up to the last. A
/// skipped poll leaves the wait as it is.
class ChatPollController {
  ChatPollController({required this.poll, this.delays = chatPollDelays})
      : assert(delays.isNotEmpty);

  /// Returns whether new messages arrived, or null when the poll was
  /// skipped (e.g. the first load is still running). A skipped poll doesn't
  /// count as quiet: on a cold server the first load can take a minute, and
  /// counting it would leave a 30 s wait just as a reply is most likely.
  final Future<bool?> Function() poll;
  final List<Duration> delays;

  Timer? _timer;
  int _step = 0;
  bool _inFlight = false;
  // A reset that arrived during a poll, applied when that poll ends.
  bool _resetPending = false;
  bool _running = false;
  bool _disposed = false;

  /// Starts waiting for the first poll. The screen has just loaded the
  /// conversation, so there's no need to poll straight away.
  void start() {
    if (_disposed) return;
    _running = true;
    _step = 0;
    _schedule();
  }

  /// Stops polling, e.g. while the app is in the background.
  void pause() {
    _running = false;
    _timer?.cancel();
    _timer = null;
  }

  /// Polls now (the app just came back, so messages may be waiting), then
  /// carries on with the usual waits. Does nothing if polling wasn't paused:
  /// Android also reports "resumed" after the notification shade or a system
  /// dialog, and an extra poll there would only cost battery and reset the
  /// backoff.
  void resume() {
    if (_disposed || _running) return;
    _running = true;
    _timer?.cancel();
    _timer = null;
    _step = 0;
    _run();
  }

  /// Goes back to the shortest wait, e.g. after sending a message, since a
  /// reply is likely soon.
  void reset() {
    if (_disposed) return;
    _step = 0;
    if (_inFlight) {
      _resetPending = true;
      return;
    }
    if (_running) _schedule();
  }

  void dispose() {
    _disposed = true;
    pause();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(delays[_step], _run);
  }

  Future<void> _run() async {
    _timer = null;
    // A poll is already running; it schedules the next one when it ends.
    if (_inFlight || !_running || _disposed) return;
    _inFlight = true;
    _resetPending = false;
    bool? gotNew = false;
    try {
      gotNew = await poll();
    } catch (_) {
      // The poll callback is expected to handle its own errors; treat a
      // stray one as a quiet poll so polling carries on.
    } finally {
      _inFlight = false;
    }
    final resetPending = _resetPending;
    _resetPending = false;
    if (!_running || _disposed) return;
    if (gotNew == true || resetPending) {
      _step = 0;
    } else if (gotNew == false) {
      _step = (_step + 1).clamp(0, delays.length - 1);
    }
    _schedule();
  }
}
