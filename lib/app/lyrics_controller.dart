import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/lyrics.dart';
import '../core/models.dart';

class LyricsController extends ChangeNotifier {
  LyricsController(this._repository);

  final LyricsRepository? _repository;
  Future<TrackLyrics?> Function(int id)? localLyrics;
  int? _localId;
  LyricsTrackKey? _key;
  TrackLyrics? _lyrics;
  bool _requested = false;
  int _generation = 0;

  TrackLyrics? get lyrics => _lyrics;
  bool get isOpen => _requested && _lyrics != null;

  void sync(Track? track) {
    final repository = _repository;
    final localId = track?.isLocal == true ? track!.id : null;
    if (repository == null && localId == null && _localId == null) return;
    final key = track == null || track.isLocal
        ? null
        : LyricsRepository.keyOf(track);
    if (_key == key && _localId == localId) return;
    _localId = localId;
    _key = key;
    final generation = ++_generation;
    _lyrics = null;
    if (track == null) _requested = false;
    notifyListeners();
    final pending = localId != null
        ? localLyrics?.call(localId)
        : key == null
        ? null
        : repository?.load(key);
    if (pending == null) return;
    unawaited(
      pending.then((lyrics) {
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
