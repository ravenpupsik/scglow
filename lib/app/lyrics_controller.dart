import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/lyrics.dart';
import '../core/models.dart';

class LyricsController extends ChangeNotifier {
  LyricsController(this._repository);

  final LyricsRepository? _repository;
  LyricsTrackKey? _key;
  TrackLyrics? _lyrics;
  bool _requested = false;
  int _generation = 0;

  TrackLyrics? get lyrics => _lyrics;
  bool get isOpen => _requested && _lyrics != null;

  void sync(Track? track) {
    final repository = _repository;
    if (repository == null) return;
    final key = track == null ? null : LyricsRepository.keyOf(track);
    if (_key == key) return;
    _key = key;
    final generation = ++_generation;
    _lyrics = null;
    if (key == null) _requested = false;
    notifyListeners();
    if (key == null) return;
    unawaited(
      repository.load(key).then((lyrics) {
        if (generation != _generation || lyrics == null) return;
        _lyrics = lyrics;
        notifyListeners();
      }),
    );
  }

  void open() {
    if (isOpen || _lyrics == null) return;
    _requested = true;
    notifyListeners();
  }

  void close() {
    if (!_requested) return;
    _requested = false;
    notifyListeners();
  }
}
