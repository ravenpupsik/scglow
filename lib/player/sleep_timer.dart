import 'dart:async';

import 'package:flutter/foundation.dart';

/// One session only. Wall-clock time keeps counting while the player is paused.
class SleepTimer extends ChangeNotifier {
  SleepTimer(this._pause, this._now);

  final Future<void> Function() _pause;
  final DateTime Function() _now;
  Timer? _ticker;
  DateTime? _deadline;
  bool _afterTrack = false;
  bool get afterTrack => _afterTrack;
  bool get active => _deadline != null || afterTrack;
  Duration get remaining {
    final left = _deadline?.difference(_now()) ?? Duration.zero;
    return left.isNegative ? Duration.zero : left;
  }

  void start(Duration duration) {
    if (duration <= Duration.zero) return;
    _ticker?.cancel();
    _afterTrack = false;
    _deadline = _now().add(duration);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (remaining == Duration.zero) {
        cancel();
        unawaited(_pause());
      } else {
        notifyListeners();
      }
    });
    notifyListeners();
  }

  void atTrackEnd() {
    _ticker?.cancel();
    _deadline = null;
    _afterTrack = true;
    notifyListeners();
  }

  void cancel() {
    if (!active) return;
    _ticker?.cancel();
    _deadline = null;
    _afterTrack = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
