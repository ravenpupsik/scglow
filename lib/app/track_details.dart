import 'package:flutter/foundation.dart';

import '../core/errors.dart';
import '../core/models.dart';
import '../core/sc_api.dart';

class TrackDetails {
  TrackDetails(this.track);

  Track track;
  List<TrackComment>? comments;
  List<Track>? related;
  ScException? error;
  bool get loading => (comments == null || related == null) && error == null;
}

class TrackDetailsController extends ChangeNotifier {
  TrackDetailsController({required ScApi api, required this.onAuthProblem})
      : _api = api;

  final ScApi _api;
  final void Function(String source, ScAuthExpired error) onAuthProblem;
  final Map<int, TrackDetails> _cache = {};
  final Map<int, Track> _resolved = {};
  final Map<int, Future<Track>> _inflight = {};
  final Set<int> _gaveUp = {};

  void Function(Track track)? onResolved;

  TrackDetails of(Track track) {
    final existing = _cache[track.id];
    if (existing != null) return existing;
    final d = TrackDetails(_resolved[track.id] ?? track);
    _cache[track.id] = d;
    if(track.isLocal){
      d.comments=const [];
      d.related=const [];
      return d;
    }
    _load(d);
    return d;
  }

  void retry(Track track) {
    _resolved.remove(track.id);
    _gaveUp.remove(track.id);
    _cache.remove(track.id);
    of(track);
    notifyListeners();
  }

  bool _incomplete(Track t) =>
      !t.isLocal && (t.isStub || t.title.isEmpty || t.countsMissing);

  // One GET tracks/{id} per id for a stub or for hidden counts.
  // Lists must not call this.
  Future<void> ensureFull(Track track) {
    if (!_incomplete(track)) return Future.value();
    final known = _resolved[track.id];
    if (known != null) {
      _apply(known);
      if (!track.sameShownMeta(known)) onResolved?.call(known);
      return Future.value();
    }
    if (_gaveUp.contains(track.id)) return Future.value();
    return _full(track.id).then((t) {
      _apply(t);
    }, onError: (Object e, StackTrace _) {
      if (e is ScAuthExpired) onAuthProblem('details.counts', e);
    });
  }

  void _apply(Track track) {
    final d = _cache[track.id];
    if (d == null || identical(d.track, track)) return;
    d.track = track;
    notifyListeners();
  }

  Future<Track> _full(int id) {
    final known = _resolved[id];
    if (known != null) return Future.value(known);
    final running = _inflight[id];
    if (running != null) return running;
    final fut = _api.track(id).then((t) {
      _resolved[id] = t;
      onResolved?.call(t);
      return t;
    }).onError((Object e, StackTrace s) {
      _gaveUp.add(id);
      Error.throwWithStackTrace(e, s);
    }).whenComplete(() {
      _inflight.remove(id);
    });
    _inflight[id] = fut;
    return fut;
  }

  Future<void> _load(TrackDetails d) async {
    try {
      // Stubs are filled for any details load. Counts stay out of this path:
      // the capsule asks for comments while a track is merely playing.
      if ((d.track.isStub || d.track.title.isEmpty) &&
          !_gaveUp.contains(d.track.id)) {
        d.track = _resolved[d.track.id] ?? await _full(d.track.id);
        notifyListeners();
      }
      d.comments = await _api.comments(d.track.id);
      notifyListeners();
      d.related = await _api.related(d.track.id);
    } on ScException catch (e) {
      if (e is ScAuthExpired) onAuthProblem('details.load', e);
      d.error = e;
      d.comments ??= const [];
      d.related ??= const [];
    }
    notifyListeners();
  }
}
