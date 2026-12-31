import 'dart:math';

import '../core/models.dart';

enum LoopMode { off, all, one }

class PlayQueue {
  PlayQueue({Random? random}) : _random = random ?? Random();

  final Random _random;

  List<Track> _items = [];
  int _index = -1;
  bool _shuffle = false;
  LoopMode repeat = LoopMode.off;

  List<Track>? _unshuffled;

  List<Track> get items => List.unmodifiable(_items);
  int get length => _items.length;
  Track trackAt(int index) => _items[index];
  int get index => _index;
  bool get shuffle => _shuffle;
  bool get isEmpty => _items.isEmpty;

  Track? get current =>
      _index >= 0 && _index < _items.length ? _items[_index] : null;

  List<Track> get upNext =>
      _index + 1 < _items.length ? _items.sublist(_index + 1) : const [];

  void setTracks(List<Track> tracks, {int start = 0, bool? shuffle}) {
    _items = [...tracks];
    _index = _items.isEmpty ? -1 : start.clamp(0, _items.length - 1);
    _unshuffled = null;
    if (shuffle != null) _shuffle = shuffle;
    if (_shuffle && _items.isNotEmpty) {
      final cur = _items[_index];
      final rest = [..._items]..removeAt(_index);
      _unshuffled = [..._items.sublist(_index + 1)];
      rest.shuffle(_random);
      _items = [cur, ...rest];
      _index = 0;
    }
  }

  void restore(List<Track> tracks, int index, {bool shuffle = false}) {
    _items = [...tracks];
    _index = _items.isEmpty ? -1 : index.clamp(0, _items.length - 1);
    _shuffle = shuffle;
    _unshuffled = null;
  }

  void setShuffle(bool on) {
    if (on == _shuffle) return;
    _shuffle = on;
    final head = _items.sublist(0, _index + 1);
    final rest = upNext;
    if (on) {
      _unshuffled = [...rest];
      final shuffled = [...rest]..shuffle(_random);
      _items = [...head, ...shuffled];
    } else {
      final saved = _unshuffled;
      _unshuffled = null;
      if (saved != null) {
        // Count occurrences. A queued encore must survive a shuffle cycle.
        final remaining = <int, int>{};
        for (final t in rest) {
          remaining[t.id] = (remaining[t.id] ?? 0) + 1;
        }
        bool take(Track t) {
          final count = remaining[t.id] ?? 0;
          if (count == 0) return false;
          remaining[t.id] = count - 1;
          return true;
        }
        final ordered = saved.where(take).toList();
        ordered.addAll(rest.where(take));
        _items = [...head, ...ordered];
      }
    }
  }

  void cycleRepeat() {
    repeat = LoopMode.values[(repeat.index + 1) % LoopMode.values.length];
  }

  int? nextIndex({bool auto = false}) {
    if (_items.isEmpty) return null;
    if (auto && repeat == LoopMode.one) return _index;
    if (_index + 1 < _items.length) return _index + 1;
    if (repeat != LoopMode.off) return 0;
    return null;
  }

  int? previousIndex() {
    if (_items.isEmpty) return null;
    if (_index > 0) return _index - 1;
    if (repeat == LoopMode.all) return _items.length - 1;
    return null;
  }

  void jumpTo(int i) {
    if (i >= 0 && i < _items.length) _index = i;
  }

  void moveUpNext(int from, int to) {
    final base = _index + 1;
    final n = _items.length - base;
    if (from < 0 || from >= n || to < 0 || to > n) return;
    final t = _items.removeAt(base + from);
    final dest = to > from ? to - 1 : to;
    _items.insert(base + dest, t);
    _unshuffled = null;
  }

  List<Track> clearUpNext() {
    final removed = upNext;
    _items = _items.sublist(0, _index + 1);
    return removed;
  }

  // Undo only in this queue, before playback has passed the removed slot.
  bool Function()? removeUpcoming(int offset) {
    final at = _index + 1 + offset;
    if (offset < 0 || at >= length) return null;
    final items = _items;
    final removed = items.removeAt(at);
    final next = at < length ? items[at].id : null;
    var restored = false;
    return () {
      if (restored || !identical(items, _items) || at <= _index ||
          at > length || (at < length ? items[at].id : null) != next) {
        return false;
      }
      items.insert(at, removed);
      restored = true;
      return true;
    };
  }

  void restoreUpNext(List<Track> tracks) {
    final present = upNext.map((t) => t.id).toSet();
    _items = [..._items, ...tracks.where((t) => !present.contains(t.id))];
  }

  void playNext(Track t) {
    _removeFromUpNext(t.id);
    if (_items.isEmpty) {
      _items = [t];
      _index = 0;
      return;
    }
    _items.insert(_index + 1, t);
  }

  void add(Track t) {
    _removeFromUpNext(t.id);
    _items.add(t);
    if (_index < 0) _index = 0;
  }

  void addAll(Iterable<Track> tracks) {
    final batch = {for (final t in tracks) t.id: t};
    if (batch.isEmpty) return;
    _items = [
      ..._items.take(_index + 1),
      ..._items.skip(_index + 1).where((t) => !batch.containsKey(t.id)),
      ...batch.values,
    ];
    if (_index < 0) _index = 0;
  }

  bool remove(int trackId) {
    final i = current?.id == trackId ? _index : _items.indexWhere((t) => t.id == trackId);
    if (i < 0) return false;
    _items.removeAt(i);
    final wasCurrent = i == _index;
    if (i < _index) _index--;
    if (_index >= _items.length) _index = _items.length - 1;
    return wasCurrent;
  }

  bool replace(Track track) {
    var changed = false;
    for (var i = 0; i < _items.length; i++) {
      if (_items[i].id == track.id && !_items[i].sameShownMeta(track)) {
        _items[i] = track;
        changed = true;
      }
    }
    final saved = _unshuffled;
    if (saved != null) {
      for (var i = 0; i < saved.length; i++) {
        if (saved[i].id == track.id && !saved[i].sameShownMeta(track)) {
          saved[i] = track;
          changed = true;
        }
      }
    }
    return changed;
  }

  void _removeFromUpNext(int id) {
    for (var i = _items.length - 1; i > _index; i--) {
      if (_items[i].id == id) _items.removeAt(i);
    }
  }
}
