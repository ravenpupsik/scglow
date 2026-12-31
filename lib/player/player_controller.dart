import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/diag_log.dart';
import '../core/errors.dart';
import '../core/json_store.dart';
import '../core/models.dart';
import 'audio_backend.dart';
import 'media_controls.dart';
import 'play_queue.dart';
import 'sleep_timer.dart';

// How the current track changed, for the Focus stack and capsule animations.
enum TrackMove { forward, backward, fade }

enum _Via { jump, next, previous, replace, resume }

class PlayerController extends ChangeNotifier {
  PlayerController({
    required AudioBackend backend,
    required Future<ResolvedStream> Function(Track track,
            {bool preferProgressive})
        resolveStream,
    required this.onAuthProblem,
    MediaControls? mediaControls,
    this.unavailableOf,
    this.onUnavailable,
    this.onMessage,
    JsonStore? store,
    PlayQueue? queue,
    DateTime Function()? clock,
  })  : _backend = backend,
        _resolve = resolveStream,
        _controls = mediaControls,
        _store = store,
        _clock = clock ?? DateTime.now,
        queue = queue ?? PlayQueue() {
    _subs.addAll([
      _backend.position.listen(_onPosition),
      _backend.duration.listen((d) {
        if (d > Duration.zero) duration.value = d;
      }),
      _backend.playing.listen((p) {
        if (p == _playing) return;
        _playing = p;
        _pausedAt = p ? null : _clock();
        _controls?.setPlaying(p);
        _saveSoon();
        notifyListeners();
      }),
      _backend.completed.listen((done) {
        if (!done || current == null || _loading || !_loaded) return;
        if (_endedEarly()) {
          _onLoadFailure(
              'ended at ${_rawPosition.inSeconds}s of ${duration.value.inSeconds}s; ${_cutoffState()}');
        } else {
          _onCompleted();
        }
      }),
      _backend.error.listen(_onBackendError),
    ]);
    _controls
      ?..onButton = _onMediaButton
      ..onSeek = seek;
  }

  static const stateName = 'player_v1';
  String _stateKey = stateName;
  bool _awaitingRestore = false;

  void selectSource({required bool local}) {
    _saveTimer?.cancel();
    _stateKey = local ? 'player_files' : stateName;
    _awaitingRestore = true;
  }

  static const stalePause = Duration(minutes: 10);

  final AudioBackend _backend;
  final Future<ResolvedStream> Function(Track track, {bool preferProgressive})
      _resolve;
  final MediaControls? _controls;
  final JsonStore? _store;
  final void Function(String source, ScAuthExpired error) onAuthProblem;
  final Unavailable? Function(Track track)? unavailableOf;
  final void Function(Track track, Unavailable reason)? onUnavailable;
  final void Function(String message)? onMessage;
  final PlayQueue queue;
  final DateTime Function() _clock;
  late final sleep = SleepTimer(_sleepNow, _clock);
  bool _pauseOnOpen = false;

  Future<void> _sleepNow() async {
    _pauseOnOpen = _loading;
    if (_loaded || _playing) await _backend.pause();
    onMessage?.call('Sleep timer finished');
  }
  final List<StreamSubscription<Object?>> _subs = [];

  final ValueNotifier<Duration> position = ValueNotifier(Duration.zero);
  final ValueNotifier<Duration> duration = ValueNotifier(Duration.zero);

  bool _playing = false;
  bool _loading = false;
  bool _loaded = false;
  bool _isPreview = false;
  int _request = 0;
  double _volume = 70;
  bool _muted = false;
  Duration? _resumeAt;
  int? _resumeId;
  Duration _keepAt = Duration.zero;
  DateTime _lastTick = DateTime.fromMillisecondsSinceEpoch(0);
  Duration _rawPosition = Duration.zero;
  Timer? _saveTimer;
  int _lastSavedSecond = -1;
  Duration _openedAt = Duration.zero;
  bool _retried = false;
  DateTime? _pausedAt;
  DateTime? _resolvedAt;
  String? _lastError;
  DateTime? _lastErrorAt;

  Track? get current => queue.current;

  // Set together with the change of the current track, before listeners run.
  TrackMove lastMove = TrackMove.fade;

  void _noteMove(int index, _Via via) {
    final cur = queue.current;
    if (cur == null || index < 0 || index >= queue.length || queue.trackAt(index).id == cur.id) {
      return;
    }
    lastMove = switch (via) {
      _Via.next => TrackMove.forward,
      _Via.previous => TrackMove.backward,
      _Via.replace || _Via.resume => TrackMove.fade,
      _Via.jump => index == queue.nextIndex()
          ? TrackMove.forward
          : index == queue.previousIndex()
              ? TrackMove.backward
              : TrackMove.fade,
    };
  }

  // Swap in a fuller track object without restarting playback.
  void adopt(Track track) {
    if (!queue.replace(track)) return;
    final cur = current;
    final controls = _controls;
    if (cur != null && cur.id == track.id && controls != null) {
      unawaited(controls.setTrack(cur));
    }
    notifyListeners();
  }
  bool get playing => _playing;
  bool get loading => _loading;
  void Function(Track)? onStarted;
  bool get isPreview => _isPreview;
  double get volume => _volume;
  bool get muted => _muted;
  bool get shuffle => queue.shuffle;
  LoopMode get repeat => queue.repeat;
  List<Track> get upNext => queue.upNext;
  bool get hasTrack => current != null;

  bool _playable(Track t) => unavailableOf?.call(t) == null;

  Future<void> playTracks(List<Track> tracks,
      {int? start, bool? shuffle}) async {
    final startTrack = start != null && start >= 0 && start < tracks.length
        ? tracks[start]
        : null;
    final playable = tracks.where(_playable).toList();
    if (playable.isEmpty) {
      onMessage?.call('Nothing playable here');
      return;
    }
    var i = startTrack == null ? 0 : playable.indexOf(startTrack);
    if (i < 0) i = 0;
    if (startTrack == null && shuffle == true) {
      i = DateTime.now().microsecondsSinceEpoch % playable.length;
    }
    lastMove = TrackMove.fade;
    queue.setTracks(playable, start: i, shuffle: shuffle);
    _saveSoon();
    await _playIndex(queue.index);
  }

  // A bookmark is an explicit seek, including the final seconds of a track.
  Future<void> playMoment(Track track, Duration at) async {
    if (_loading || !_playable(track) || at.isNegative) return;
    final same = current?.id == track.id;
    final stale = !_playing && _pausedAt != null &&
        _clock().difference(_pausedAt!) >= stalePause;
    if (same && _loaded && !stale) {
      final request = _request;
      await seek(at);
      if (request == _request && !_playing) await _backend.play();
      return;
    }
    var index = same ? queue.index : queue.items.indexWhere((t) => t.id == track.id);
    if (index < 0) {
      index = queue.index + 1;
      queue.playNext(track);
    }
    await _playIndex(index, moment: at, refreshing: same && _loaded);
  }

  Future<void> _playIndex(int index,
      {Duration? startAt, Duration? moment, bool retry = false, bool refreshing = false, _Via via = _Via.jump}) async {
    if (index < 0 || index >= queue.length) return;
    if (!retry && !refreshing) {
      _pauseOnOpen = false;
      if (sleep.afterTrack && via != _Via.resume) sleep.cancel();
    }
    final request = ++_request;
    if (!retry) {
      _retried = false;
      _keepAt = Duration.zero;
    }
    if (startAt == null && !retry) _setResume(null, null);
    if (!retry) _noteMove(index, via);
    queue.jumpTo(index);
    for (var guard = 0; guard < 500; guard++) {
      final track = queue.current;
      if (track == null) break;
      if (startAt != null &&
          track.durationMs > 0 &&
          startAt >= Duration(milliseconds: track.durationMs) - const Duration(seconds: 5)) {
        startAt = null;
      }
      _loading = true;
      _loaded = false;
      _rawPosition = moment ?? startAt ?? Duration.zero;
      _openedAt = _rawPosition;
      position.value = _rawPosition;
      duration.value = Duration(milliseconds: track.durationMs);
      notifyListeners();
      try {
        final resume = startAt != null && startAt > Duration.zero;
        final stream = await _resolve(track, preferProgressive: resume || moment != null);
        if (request != _request) return;
        _resolvedAt = _clock();
        _lastError = null;
        if (resume) {
          final kind = stream.protocol.isEmpty
              ? describeStreamUrl(stream.url, _clock())
              : stream.protocol;
          final note = stream.isProgressive
              ? 'progressive'
              : 'no progressive stream, $kind';
          DiagLog.write(
              'player: ${track.id} opening at ${startAt.inSeconds}s with $note (${describeStreamUrl(stream.url, _clock())})');
        }
        _isPreview = stream.isPreview || track.isPreviewOnly;
        if (_isPreview) duration.value = const Duration(seconds: 30);
        final atStart = await _backend.open(stream.url, start: startAt, play: moment == null && !_pauseOnOpen);
        if (request != _request) return;
        if (moment != null) {
          await _backend.seek(moment);
          if (request != _request) return;
        } else if (!atStart) {
          _openedAt = Duration.zero;
          _rawPosition = Duration.zero;
          position.value = Duration.zero;
        }
        await _backend.setVolume(_muted ? 0 : _volume);
        if (request != _request) return;
        if (moment != null && !_pauseOnOpen) {
          await _backend.play();
          if (request != _request) return;
        }
        _loaded = true;
        // A refreshed stream continues the same listen unless we skipped a track.
        if (guard > 0 || (!retry && !refreshing)) onStarted?.call(track);
        _setResume(null, null);
        await _controls?.setTrack(track);
        if (request != _request) return;
        if (_pauseOnOpen) {
          _pauseOnOpen = false;
          await _backend.pause();
          if (request != _request) return;
        }
        _loading = false;
        _saveSoon();
        notifyListeners();
        return;
      } on ScUnplayable catch (e) {
        if (request != _request) return;
        onUnavailable?.call(track, e.reason);
        final i = queue.index;
        queue.remove(track.id);
        moment = null;
        startAt = null;
        if (queue.isEmpty) break;
        if (i >= queue.length) {
          if (queue.repeat == LoopMode.off) {
            queue.jumpTo(queue.length - 1);
            _stopAtEnd();
            return;
          }
          queue.jumpTo(0);
        } else {
          queue.jumpTo(i);
        }
      } on ScException catch (e) {
        if (e is ScAuthExpired) onAuthProblem('player.resolve', e);
        if (request != _request) return;
        if (startAt != null) _setResume(track, startAt);
        _loading = false;
        notifyListeners();
        onMessage?.call(friendlyError(e));
        return;
      }
    }
    if (request != _request) return;
    _loading = false;
    notifyListeners();
    onMessage?.call('Nothing playable here');
  }

  Future<void> playAt(int index) => _playIndex(index);

  /// Start a search result without replacing the rest of the queue.
  Future<void> playNow(Track track) async {
    if (!_playable(track)) return;
    if (current?.id == track.id) {
      await play();
      return;
    }
    final next = queue.index + 1;
    queue.playNext(track);
    await _playIndex(next, via: _Via.next);
  }

  // A saved position belongs to one track and is never applied to another.
  void _setResume(Track? track, Duration? at) {
    _resumeAt = track == null ? null : at;
    _resumeId = track?.id;
  }

  Duration? _resumeFor(Track track) => _resumeId == track.id ? _resumeAt : null;

  Future<void> togglePlay() async {
    final track = current;
    if (track == null) return;
    if (!_loaded) {
      if (!_loading) {
        final at = _resumeFor(track);
        await _playIndex(queue.index, startAt: at, via: _Via.resume);
      }
      return;
    }
    if (_playing) {
      await _backend.pause();
      return;
    }
    final since = _pausedAt == null ? null : _clock().difference(_pausedAt!);
    if (since != null && since >= stalePause) {
      // Signed stream links expire; reopen at the same spot instead of resuming a dead one.
      DiagLog.write('player: paused ${since.inMinutes} min, fresh stream for ${track.id}');
      await _playIndex(queue.index, startAt: _rawPosition, refreshing: true);
      return;
    }
    await _backend.play();
  }

  Future<void> play() async {
    if (!_playing) await togglePlay();
  }

  Future<void> pause() async {
    if (_playing) await _backend.pause();
  }

  Future<void> next() async {
    final i = queue.nextIndex();
    if (i != null) await _playIndex(i, via: _Via.next);
  }

  Future<void> previous() async {
    if (position.value > const Duration(seconds: 3)) {
      await seek(Duration.zero);
      return;
    }
    final i = queue.previousIndex();
    if (i == null) {
      await seek(Duration.zero);
    } else {
      await _playIndex(i, via: _Via.previous);
    }
  }

  Future<void> seek(Duration to) async {
    final end = duration.value;
    if (to.isNegative) to = Duration.zero;
    if (end > Duration.zero && to > end) to = end;
    if (!_loaded) {
      final t = current;
      if (t != null) _setResume(t, to);
      position.value = to;
      return;
    }
    position.value = to;
    _rawPosition = to;
    await _backend.seek(to);
  }

  Future<void> setVolume(double v) async {
    _volume = v.clamp(0, 100);
    _muted = _volume == 0;
    await _backend.setVolume(_volume);
    _saveSoon();
    notifyListeners();
  }

  Future<void> toggleMute() async {
    _muted = !_muted;
    if (!_muted && _volume == 0) _volume = 70;
    await _backend.setVolume(_muted ? 0 : _volume);
    _saveSoon();
    notifyListeners();
  }

  void toggleShuffle() {
    queue.setShuffle(!queue.shuffle);
    _saveSoon();
    notifyListeners();
  }

  void cycleRepeat() {
    queue.cycleRepeat();
    _saveSoon();
    notifyListeners();
  }

  void moveUpNext(int from, int to) {
    queue.moveUpNext(from, to);
    _saveSoon();
    notifyListeners();
  }

  VoidCallback? removeUpcoming(int offset) {
    final restore = queue.removeUpcoming(offset);
    if (restore == null) return null;
    _saveSoon();
    notifyListeners();
    return () {
      if (!restore()) return;
      _saveSoon();
      notifyListeners();
    };
  }

  List<Track> clearUpNext() {
    final removed = queue.clearUpNext();
    _saveSoon();
    notifyListeners();
    return removed;
  }

  void restoreUpNext(List<Track> tracks) {
    queue.restoreUpNext(tracks);
    _saveSoon();
    notifyListeners();
  }

  bool playNext(Track t) {
    if (!_playable(t)) return false;
    final wasEmpty = queue.isEmpty;
    queue.playNext(t);
    _saveSoon();
    notifyListeners();
    if (wasEmpty) _playIndex(0);
    return true;
  }

  bool addToQueue(Track t) => addManyToQueue([t]);

  bool addManyToQueue(Iterable<Track> tracks) {
    final playable = tracks.where(_playable).toList();
    if (playable.isEmpty) return false;
    final wasEmpty = queue.isEmpty;
    queue.addAll(playable);
    _saveSoon();
    notifyListeners();
    if (wasEmpty) _playIndex(0);
    return true;
  }

  Future<void> stop({bool preserve=false}) async {
    sleep.cancel();
    _pauseOnOpen = false;
    _request++;
    _awaitingRestore = preserve;
    _loading = false;
    _loaded = false;
    _isPreview = false;
    _retried = false;
    _pausedAt = _resolvedAt = _lastErrorAt = null;
    _lastError = null;
    _keepAt = _rawPosition = _openedAt = Duration.zero;
    _lastSavedSecond = -1;
    await _backend.stop();
    await _controls?.clear();
    queue.setTracks(const [], shuffle: false);
    queue.repeat = LoopMode.off;
    _playing = false;
    position.value = Duration.zero;
    duration.value = Duration.zero;
    _saveTimer?.cancel();
    _setResume(null,null);
    if(!preserve)await _store?.delete(_stateKey);
    notifyListeners();
  }

  void _onPosition(Duration p) {
    if (_loading) return;
    _rawPosition = p;
    final now = DateTime.now();
    if (now.difference(_lastTick) >= const Duration(milliseconds: 80)) {
      _lastTick = now;
      position.value = p;
    }
    _controls?.setTimeline(p, duration.value);
    final s = p.inSeconds;
    if (s % 5 == 0 && s != _lastSavedSecond) {
      _lastSavedSecond = s;
      _saveSoon();
    }
  }

  Future<void> _onCompleted() async {
    if (sleep.afterTrack) {
      sleep.cancel();
      _stopAtEnd();
      onMessage?.call('Sleep timer finished');
      return;
    }
    final i = queue.nextIndex(auto: true);
    if (i == null) {
      _stopAtEnd();
      return;
    }
    if (i == queue.index) {
      await _backend.seek(Duration.zero);
      await _backend.play();
      return;
    }
    await _playIndex(i, via: _Via.next);
  }

  void _stopAtEnd() {
    _loading = false;
    _loaded = false;
    _playing = false;
    _setResume(null, null);
    position.value = Duration.zero;
    _controls?.setPlaying(false);
    _saveSoon();
    notifyListeners();
  }

  void _onMediaButton(MediaButton button) {
    switch (button) {
      case MediaButton.play:
        play();
      case MediaButton.pause:
        pause();
      case MediaButton.next:
        next();
      case MediaButton.previous:
        previous();
      case MediaButton.stop:
        pause();
    }
  }

  bool _endedEarly() {
    final d = duration.value;
    return d > const Duration(seconds: 5) &&
        _rawPosition < d - const Duration(seconds: 5);
  }

  String _cutoffState() {
    final now = _clock();
    final linkAge = _resolvedAt == null ? '?' : '${now.difference(_resolvedAt!).inSeconds}s';
    final err = _lastError == null
        ? 'no backend error'
        : 'last error ${now.difference(_lastErrorAt!).inSeconds}s ago: $_lastError';
    return 'opened at ${_openedAt.inSeconds}s, link age $linkAge, playing $_playing, $err';
  }

  // Host, kind and expiry of a signed stream link; never the path or signature.
  static String describeStreamUrl(String url, DateTime now) {
    final u = Uri.tryParse(url);
    if (u == null || u.host.isEmpty) return 'unparsed link';
    final kind = u.path.endsWith('.m3u8') || u.path.contains('/playlist')
        ? 'hls'
        : 'progressive';
    int? epoch;
    final q = u.queryParameters;
    final expires = q['Expires'] ?? q['expires'];
    if (expires != null) epoch = int.tryParse(expires);
    final policy = q['Policy'];
    if (epoch == null && policy != null) {
      try {
        final norm = policy.replaceAll('-', '+').replaceAll('_', '=').replaceAll('~', '/');
        final text = utf8.decode(base64.decode(base64.normalize(norm)));
        final m = RegExp(r'"AWS:EpochTime"\s*:\s*(\d+)').firstMatch(text);
        if (m != null) epoch = int.parse(m.group(1)!);
      } catch (_) {}
    }
    final left = epoch == null
        ? 'expiry unknown'
        : 'expires in ${DateTime.fromMillisecondsSinceEpoch(epoch * 1000, isUtc: true).difference(now).inSeconds}s';
    return '${u.host}, $kind, $left';
  }

  void _onBackendError(String error) {
    _lastError = _scrubUrls(error);
    _lastErrorAt = _clock();
    final track = current;
    DiagLog.write('player: backend error on ${track?.id}: ${_scrubUrls(error)}');
    if (track == null || _loading || !_loaded) return;
    if (_rawPosition - _openedAt > const Duration(seconds: 1)) {
      onMessage?.call('Playback problem');
      return;
    }
    _onLoadFailure('backend error');
  }

  // A stream that fails to start is never a finished or removed track: retry once, then stop in place.
  void _onLoadFailure(String why) {
    final track = current;
    if (track == null) return;
    final at = _openedAt;
    if (!_retried) {
      _retried = true;
      _keepAt = at;
      if (at > Duration.zero) {
        DiagLog.write('player: ${track.id} failed to start at ${at.inSeconds}s ($why); fresh stream from 0, one retry');
      } else {
        DiagLog.write('player: ${track.id} failed to start ($why); fresh stream, one retry');
      }
      _playIndex(queue.index, retry: true);
      return;
    }
    DiagLog.write('player: ${track.id} failed to start again ($why); stopped');
    _request++;
    _backend.stop();
    _loading = false;
    _loaded = false;
    _playing = false;
    final keep = _keepAt > at ? _keepAt : at;
    _setResume(track, keep > Duration.zero ? keep : null);
    position.value = keep;
    _controls?.setPlaying(false);
    onMessage?.call(friendlyError(const ScStreamFailed()));
    _saveSoon();
    notifyListeners();
  }

  static String _scrubUrls(String text) => DiagLog.scrub(
      text.replaceAll(RegExp(r'https?://\S+'), '[url]'));

  Future<void> restore() async {
    final key = _stateKey;
    final request = _request;
    _awaitingRestore = true;
    try {
      final data = await _store?.read(key);
      if (key != _stateKey || request != _request || !queue.isEmpty) return;
      await _restoreSnapshot(data);
    } finally {
      if (key == _stateKey) _awaitingRestore = false;
    }
  }

  Future<void> _restoreSnapshot(Map<String, dynamic>? data) async {
    if (data == null) return;
    try {
      final tracks = ((data['queue'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => Track.fromJson(e.cast<String, dynamic>()))
          .toList();
      queue.restore(tracks, (data['index'] as int?) ?? 0,
          shuffle: (data['shuffle'] as bool?) ?? false);
      queue.repeat = LoopMode.values
              .where((r) => r.name == data['repeat'])
              .firstOrNull ??
          LoopMode.off;
      _volume = ((data['volume'] as num?) ?? 70).clamp(0, 100).toDouble();
      _muted = (data['muted'] as bool?) ?? false;
      final pos = Duration(milliseconds: (data['positionMs'] as int?) ?? 0);
      final cur = queue.current;
      if (cur != null) {
        duration.value = Duration(
            milliseconds: cur.isPreviewOnly ? 30000 : cur.durationMs);
        // Cached duration is only an estimate, especially during a rescan.
        final at = pos.isNegative ? Duration.zero : pos;
        _setResume(cur, at);
        position.value = at;
        await _controls?.setTrack(cur);
        await _controls?.setPlaying(false);
      }
      await _backend.setVolume(_muted ? 0 : _volume);
      notifyListeners();
    } catch (_) {}
  }

  Map<String, dynamic> snapshot() {
    final from = (queue.index - 50).clamp(0, queue.length);
    final to = (queue.index + 1000).clamp(0, queue.length);
    return {
      'queue': [for (var i = from; i < to; i++) queue.trackAt(i).toJson()],
      'index': queue.index - from,
      'positionMs': (_loaded ? _rawPosition : (_resumeAt ?? Duration.zero))
          .inMilliseconds,
      'shuffle': queue.shuffle,
      'repeat': queue.repeat.name,
      'volume': _volume,
      'muted': _muted,
    };
  }

  void _saveSoon() {
    if (_store == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), save);
  }

  Future<void> save() async {
    _saveTimer?.cancel();
    // A focus change during a folder scan must not erase the saved queue.
    if (_awaitingRestore && queue.isEmpty) return;
    final store = _store;
    if (store == null) return;
    if (queue.isEmpty) {
      await store.delete(_stateKey);
      return;
    }
    await store.write(_stateKey, snapshot());
  }

  Future<void> shutdown() async {
    sleep.cancel();
    _saveTimer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    await _backend.dispose();
  }

  @override
  void dispose() {
    sleep.dispose();
    _saveTimer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _backend.dispose();
    position.dispose();
    duration.dispose();
    super.dispose();
  }
}
