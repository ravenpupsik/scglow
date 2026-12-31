import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/json_store.dart';
import '../core/models.dart';
import 'search_index.dart';

enum Rule { manual, recent, repeat, forgotten, long, artist, unheard }

class Shelf {
  Shelf(
    this.id,
    this.name, {
    this.folder = '',
    this.rule = Rule.manual,
    this.artist = '',
    this.description = '',
    this.pinned = false,
    this.coverId,
    List<int>? ids,
  }) : ids = ids ?? [];
  final int id;
  String name, folder, artist, description;
  Rule rule;
  bool pinned;
  int? coverId;
  String? artwork(List<Track> tracks) {
    if (coverId != null) {
      final cover = tracks.where((t) => t.id == coverId).firstOrNull;
      if (cover?.artworkUrl != null) return cover!.artworkUrl;
    }
    return tracks.firstOrNull?.artworkUrl;
  }

  final List<int> ids;
  bool get manual => rule == Rule.manual;
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'folder': folder,
    'rule': rule.name,
    'artist': artist,
    'description': description,
    'pin': pinned,
    'cover': coverId,
    'ids': [...ids],
  };
  factory Shelf.read(Map m) => Shelf(
    m['id'],
    m['name'],
    folder: m['folder'],
    rule: Rule.values.byName(m['rule']),
    artist: m['artist'],
    description: m['description'],
    pinned: m['pin'],
    coverId: m['cover'],
    ids: List<int>.from(m['ids']),
  );
}

typedef Listen = ({int id, int at});
typedef Moment = ({int id, int ms});

/// Local collection, separate from the replaceable SoundCloud cache.
/// Track references contain display metadata only, never playable URLs.
class Collection extends ChangeNotifier {
  Collection(this.store);
  final JsonStore store;
  final shelves = <Shelf>[];
  final history = <Listen>[];
  final moments = <Moment>[];
  final pins = <int>{};
  final folders = <String>{};
  final queries = <String>[];
  final _tracks = <int, Track>{};
  SearchIndex? _index;
  Iterable<Track> searchMatches(String query) sync* {
    yield* (_index ??= SearchIndex(_tracks.values)).matches(query);
  }
  List<Track> searchTracks(String query) => searchMatches(query).toList();
  bool recording = true;
  bool failed = false;
  int? _uid;
  int _epoch = 0;
  Future<void> _pending = Future.value();
  Future<void> get saved => _pending;
  bool get ready => _uid != null;
  void close() {
    _index = null;
    _epoch++;
    _uid = null;
    shelves.clear();
    moments.clear();
    history.clear();
    pins.clear();
    folders.clear();
    queries.clear();
    _tracks.clear();
    recording = true;
    failed = false;
    notifyListeners();
  }

  Future<void> open(int uid) async {
    if (_uid == uid) return;
    close();
    final epoch = _epoch;
    await _pending;
    try {
      final data = await store.read('collection_$uid', strict: true);
      if (epoch != _epoch) return;
      if (data != null) {
        final tracks = (data['tracks'] as List)
            .map((m) => Track.fromJson(Map<String, dynamic>.from(m)))
            .toList();
        final lists = (data['lists'] as List)
            .map((m) => Shelf.read(m))
            .toList();
        final events = (data['history'] as List)
            .map<Listen>((e) => (id: e[0] as int, at: e[1] as int))
            .toList();
        pins.addAll(List<int>.from(data['pins']));
        folders.addAll(List<String>.from(data['folders'] ?? const []));
        queries.addAll(List<String>.from(data['queries']));
        recording = data['recording'] as bool;
        _tracks.addAll({for (final t in tracks) t.id: t});
        for(final pair in data['moments'] as List? ?? const []) {
          if (pair is List && pair.length == 2 && _tracks.containsKey(pair[0]) &&
              pair[1] is int && pair[1] >= 0) {
            moments.add((id:pair[0] as int, ms:pair[1] as int));
          }
        }
        if (events.any((event) => !_tracks.containsKey(event.id)) ||
            lists.any((list) => list.ids.any((id) => !_tracks.containsKey(id)))) {
          throw const FormatException('Missing track in collection');
        }
        shelves.addAll(lists);
        history.addAll(events);
      }
    } catch (_) {
      if (epoch != _epoch) return;
      close();
      failed = true;
      notifyListeners();
      return;
    }
    _uid = uid;
    _index = null;
    notifyListeners();
  }

  void save() {
    _index = null;
    final uid = _uid;
    if (uid == null) return;
    folders.addAll(shelves.map((s) => s.folder).where((f) => f.isNotEmpty));
    final keep = {
      for (final m in moments) m.id,
      for (final e in history) e.id,
      for (final s in shelves) ...s.ids,
    };
    _tracks.removeWhere((id, _) => !keep.contains(id));
    final data = <String, dynamic>{
      'tracks': [for (final t in _tracks.values) t.toJson()..remove('media')],
      'lists': [for (final s in shelves) s.toJson()],
      'moments':[for(final m in moments)[m.id,m.ms]],
      'history': [
        for (final e in history) [e.id, e.at],
      ],
      'recording': recording,
      'pins': pins.toList(),
      'folders': folders.toList(),
      'queries': [...queries],
    };
    final epoch = _epoch;
    _pending = _pending.then((_) async {
      try {
        await store.write('collection_$uid', data);
        if (epoch == _epoch && failed) {
          failed = false;
          notifyListeners();
        }
      } catch (_) {
        if (epoch == _epoch) {
          failed = true;
          notifyListeners();
        }
      }
    });
    notifyListeners();
  }

  void _remember(Track t) {
    _tracks[t.id] = Track.fromJson(t.toJson()..remove('media'));
  }

  bool bookmark(Track track, Duration at) {
    if (!ready || at.isNegative || track.isLocal != (_uid == 0)) return false;
    final ms = at.inMilliseconds;
    if (moments.any((m) => m.id == track.id && (m.ms-ms).abs()<1000)) return false;
    _remember(track);
    moments.insert(0,(id:track.id,ms:ms));
    save();
    return true;
  }

  void removeMoment(Moment m) {
    if(moments.remove(m)) save();
  }

  void listen(Track t, {int? at}) {
    if (!ready || !recording) return;
    _remember(t);
    history.insert(0, (
      id: t.id,
      at: at ?? DateTime.now().millisecondsSinceEpoch,
    ));
    if (history.length > 1000) history.removeLast();
    save();
  }

  void search(String query) {
    if (!ready || !recording || query.contains('://')) return;
    queries.remove(query);
    queries.insert(0, query);
    if (queries.length > 10) queries.removeLast();
    save();
  }

  void clearHistory() {
    history.clear();
    queries.clear();
    save();
  }

  Track? lookup(int id) => _tracks[id];
  Iterable<Track> get tracks => _tracks.values;
  List<Track> get recent =>
      history.map((e) => e.id).toSet().map(lookup).whereType<Track>().toList();
  Shelf? byId(int id) => shelves.where((s) => s.id == id).firstOrNull;
  Shelf create(
    String name, {
    Rule rule = Rule.manual,
    String folder = '',
    String artist = '',
    String description = '',
    Iterable<Track> tracks = const [],
  }) {
    final s = Shelf(
      DateTime.now().microsecondsSinceEpoch,
      name,
      folder: folder,
      rule: rule,
      artist: artist,
      description: description,
    );
    shelves.add(s);
    if (s.manual) {
      add(s, tracks);
    } else {
      save();
    }
    return s;
  }

  int add(Shelf s, Iterable<Track> tracks) {
    if (!s.manual || !shelves.contains(s)) return 0;
    final seen = s.ids.toSet();
    final before = s.ids.length;
    for (final t in tracks) {
      if (!seen.add(t.id)) continue;
      _remember(t);
      s.ids.add(t.id);
    }
    save();
    return s.ids.length - before;
  }

  List<Track> resolve(Shelf shelf, List<Track> library, {List<Track>? likes}) {
    if (shelf.manual) return shelf.ids.map(lookup).whereType<Track>().toList();
    final counts = <int, int>{};
    final last = <int, int>{};
    for (final e in history) {
      counts[e.id] = (counts[e.id] ?? 0) + 1;
      last.putIfAbsent(e.id, () => e.at);
    }
    final month = DateTime.now()
        .subtract(const Duration(days: 30))
        .millisecondsSinceEpoch;
    return switch (shelf.rule) {
      Rule.manual => [],
      Rule.recent => (likes ?? library).take(50).toList(),
      Rule.repeat =>
        recent.where((t) => counts[t.id]! >= 2).toList()
          ..sort((a, b) => counts[b.id]!.compareTo(counts[a.id]!)),
      Rule.forgotten =>
        library
            .where((t) => last.containsKey(t.id) && last[t.id]! < month)
            .toList(),
      Rule.unheard =>
        (likes ?? library).where((t) => !last.containsKey(t.id)).toList(),
      Rule.long => library.where((t) => t.durationMs >= 600000).toList(),
      Rule.artist =>
        library
            .where(
              (t) => t.artistName.toLowerCase().contains(
                shelf.artist.toLowerCase(),
              ),
            )
            .toList(),
    };
  }

  List<Track> localPicks(List<Track> library) {
    final artists = recent.take(20).map((t) => t.artistName).toSet();
    final skip = recent.take(12).map((t) => t.id).toSet();
    final options = library
        .where((t) => !skip.contains(t.id) && !t.isBlocked)
        .toList();
    return [
      ...options.where((t) => artists.contains(t.artistName)),
      ...options.where((t) => !artists.contains(t.artistName)),
    ].take(30).toList();
  }
}
