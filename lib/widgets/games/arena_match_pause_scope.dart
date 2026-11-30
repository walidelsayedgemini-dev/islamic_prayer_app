import 'dart:async';

import 'package:flutter/widgets.dart';

/// Shares a match's pause state with all engine widgets without coupling their
/// state to navigation or app-wide providers.
class ArenaMatchPauseScope extends InheritedNotifier<ValueNotifier<bool>> {
  const ArenaMatchPauseScope({
    super.key,
    required ValueNotifier<bool> pauseNotifier,
    required super.child,
  }) : super(notifier: pauseNotifier);

  static ValueNotifier<bool>? notifierOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<ArenaMatchPauseScope>()
        ?.notifier;
  }

  static bool isPausedOf(BuildContext context) =>
      notifierOf(context)?.value ?? false;
}

class _ScheduledMatchTask {
  _ScheduledMatchTask(this.remaining, this.callback);

  Duration remaining;
  final VoidCallback callback;
  Timer? timer;
  DateTime? startedAt;
}

/// Keeps delayed mechanics (reveal flips, AI moves, warnings) frozen with the
/// round instead of letting wall-clock timers elapse under a pause overlay.
class ArenaMatchScheduler {
  ArenaMatchScheduler({DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final Set<_ScheduledMatchTask> _tasks = {};
  bool _paused = false;
  bool _disposed = false;

  void schedule(Duration delay, VoidCallback callback) {
    if (_disposed) return;
    final task = _ScheduledMatchTask(delay, callback);
    _tasks.add(task);
    if (!_paused) _arm(task);
  }

  void setPaused(bool paused) {
    if (_disposed || _paused == paused) return;
    _paused = paused;
    if (paused) {
      final now = _clock();
      for (final task in _tasks) {
        final startedAt = task.startedAt;
        if (task.timer == null || startedAt == null) continue;
        task.timer!.cancel();
        task.timer = null;
        final elapsed = now.difference(startedAt);
        final remainingMicros =
            task.remaining.inMicroseconds - elapsed.inMicroseconds;
        task.remaining = Duration(
          microseconds: remainingMicros < 0 ? 0 : remainingMicros,
        );
      }
    } else {
      for (final task in _tasks.toList()) {
        _arm(task);
      }
    }
  }

  void _arm(_ScheduledMatchTask task) {
    task.startedAt = _clock();
    task.timer = Timer(task.remaining, () {
      task.timer = null;
      _tasks.remove(task);
      if (!_disposed && !_paused) task.callback();
    });
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final task in _tasks) {
      task.timer?.cancel();
    }
    _tasks.clear();
  }
}
