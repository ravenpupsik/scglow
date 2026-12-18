import 'dart:io';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:crypto/crypto.dart';
import 'package:audio_metadata_reader/audio_metadata_reader.dart';

import '../core/music_provider.dart';
import '../core/errors.dart';
import '../core/json_store.dart';
import '../core/lyrics.dart';
import '../core/models.dart';

enum MusicSource { soundCloud, files }

class MusicServiceManager extends ValueNotifier<MusicSource> {
  MusicServiceManager(this.cloud, JsonStore store)
    : files = LocalMusicProvider(store),
      super(MusicSource.soundCloud);
  final MusicProvider cloud;
  final LocalMusicProvider files;
  bool get local => value == MusicSource.files;
  MusicProvider get active => local ? files : cloud;
  Future<ResolvedStream> resolve(Track t, {bool preferProgressive = false}) {
    if (local != t.isLocal) throw const ScUnplayable('Source changed');
    return active.resolveStream(t, preferProgressive: preferProgressive);
  }
}

int fileId(String path) =>
    -int.parse(
      sha256
          .convert(utf8.encode(p.normalize(path).toLowerCase()))
          .toString()
          .substring(0, 13),
      radix: 16,
    ) -
    1;

const audioExtensions = {
  'mp3',
  'flac',
  'wav',
  'ogg',
  'opus',
  'm4a',
  'aac',
  'wma',
  'aiff',
};
typedef SongFile = ({Track track, String path, String stamp});
const _covers = ['cover.jpg', 'folder.jpg', 'cover.png'];
String _coverStamp(String directory) {
  for (final name in _covers) {
    final stat = File(p.join(directory, name)).statSync();
    if (stat.type == FileSystemEntityType.file && stat.size < 16000000) {
      return '$name-${stat.size}-${stat.modified.microsecondsSinceEpoch}';
    }
  }
  return '';
}

Uint8List _image(String path) {
  final file = File(path);
  for (final name in _covers) {
    final f = File(p.join(file.parent.path, name));
    if (f.existsSync() && f.lengthSync() < 16000000) return f.readAsBytesSync();
  }
  return readMetadata(file, getImage: true).pictures.first.bytes;
}

Iterable<File> _walk(String root, Set<String> incomplete) sync* {
  final todo = [Directory(root)];
  while (todo.isNotEmpty) {
    try {
      for (final item in todo.removeLast().listSync(followLinks: false)) {
        if (item is Directory) todo.add(item);
        if (item is File) yield item;
      }
    } on FileSystemException {
      incomplete.add(root);
      continue;
    }
  }
}

typedef _ScanInput = ({List<String> roots, Map<int, SongFile> previous});
({
  Map<int, SongFile> files,
  Set<String> incomplete,
  int reused,
  List<Track> tracks,
  Map<String, List<int>> folders,
})
_scan(_ScanInput input) {
  final files = <int, SongFile>{};
  final incomplete = <String>{};
  final covers = <String, String>{};
  final folders = <String, List<int>>{};
  var reused = 0;
  for (final dir in input.roots) {
    final ids = folders[dir] = <int>[];
    for (final f in _walk(dir, incomplete)) {
      try {
        if (!audioExtensions.contains(
          p.extension(f.path).toLowerCase().replaceFirst('.', ''),
        )) {
          continue;
        }
        final id = fileId(f.path);
        if (files.containsKey(id)) {
          ids.add(id);
          continue;
        }
        final stat = f.statSync();
        if (stat.type != FileSystemEntityType.file) {
          incomplete.add(dir);
          continue;
        }
        final cover = covers.putIfAbsent(
          f.parent.path,
          () => _coverStamp(f.parent.path),
        );
        final stamp =
            '${stat.size}-${stat.modified.microsecondsSinceEpoch}-$cover';
        final old = input.previous[id];
        ids.add(id);
        if (old != null && old.stamp == stamp && old.path == f.path) {
          files[id] = old;
          reused++;
          continue;
        }
        final stem = p.basenameWithoutExtension(f.path);
        final split = stem.indexOf(' - ');
        var title = split > 0 ? stem.substring(split + 3) : stem,
            artist = split > 0
                ? stem.substring(0, split)
                : p.basename(f.parent.path);
        var ms = 0;
        var hasArt = cover.isNotEmpty;
        try {
          final meta = readMetadata(f, getImage: !hasArt);
          hasArt = hasArt || meta.pictures.isNotEmpty;
          if (meta.title?.trim().isNotEmpty == true) title = meta.title!.trim();
          if (meta.artist?.trim().isNotEmpty == true) {
            artist = meta.artist!.trim();
          }
          ms = meta.duration?.inMilliseconds ?? 0;
        } catch (_) {
          /* Keep files without readable tags playable. */
        }
        files[id] = (
          stamp: stamp,
          path: f.path,
          track: Track(
            id: id,
            title: title,
            artist: artist,
            durationMs: ms,
            artworkUrl: hasArt ? 'local-art:$id?$stamp' : null,
          ),
        );
      } on FileSystemException {
        incomplete.add(dir);
      }
    }
  }
  final titles = {
    for (final e in files.entries) e.key: e.value.track.title.toLowerCase(),
  };
  final sorted = files.values.map((e) => e.track).toList()
    ..sort((a, b) => titles[a.id]!.compareTo(titles[b.id]!));
  return (
    files: files,
    incomplete: incomplete,
    reused: reused,
    tracks: sorted,
    folders: folders,
  );
}

class LocalMusicProvider implements MusicProvider {
  LocalMusicProvider(this.store);
  final JsonStore store;
  List<String> roots = [];
  Map<int, SongFile> files = {};
  Set<String> incomplete = {};
  int reused = 0;
  Map<String, List<int>> _folders = {};
  int? folderCount(String path) => _folders[path]?.length;
  Future<Uint8List> image(int id) async {
    final item = files[id];
    if (item == null) throw StateError('Missing artwork');
    return compute(_image, item.path);
  }

  Future<TrackLyrics?> lyrics(int id) async {
    final path = files[id]?.path;
    if (path == null) return null;
    for (final ext in ['.lrc', '.txt']) {
      try {
        final file = File(p.setExtension(path, ext));
        if (!await file.exists() || await file.length() > 262144) continue;
        final text = await file.readAsString();
        final result = TrackLyrics.fromRecord({
          if (ext == '.lrc') 'syncedLyrics': text else 'plainLyrics': text,
        });
        if (result != null) return result;
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  final _liked = <int, int>{};
  bool loaded = false;
  Future<void> _pending = Future.value();
  Future<void> get saved => _pending;
  Future<void> load() async {
    if (loaded) return;
    final data = await store.read('local_music', strict: true);
    final paths = _uniquePaths(List<String>.from(data?['roots'] ?? []));
    final likes = <int, int>{};
    for (final e in (data?['likes'] as Map? ?? {}).entries) {
      likes[int.parse(e.key)] = e.value;
    }
    if (loaded) return;
    roots = paths;
    _liked.addAll(likes);
    loaded = true;
  }

  List<String> _uniquePaths(List<String> paths) =>
      {for (final path in paths) fileId(path): p.normalize(path)}.values
          .toList();

  Future<void> persist() {
    final data = <String, dynamic>{
      'roots': [...roots],
      'likes': {for (final e in _liked.entries) e.key.toString(): e.value},
    };
    final future = _pending.then((_) => store.write('local_music', data));
    _pending = future.catchError((Object _) {});
    return future;
  }

  Future<void> configure(List<String> paths) async {
    await load();
    final previous = roots;
    roots = _uniquePaths(paths);
    try {
      await persist();
    } catch (_) {
      roots = previous;
      rethrow;
    }
  }

  Future<void> scan() async {
    await load();
    while (true) {
      final paths = roots;
      final result = await compute(_scan, (roots: paths, previous: files));
      if (!identical(roots, paths)) continue;
      files = result.files;
      incomplete = result.incomplete;
      reused = result.reused;
      _folders = result.folders;
      _tracks = result.tracks;
      return;
    }
  }

  List<Track> _tracks = [];
  List<Track> get tracks => _tracks;
  @override
  Future<ResolvedStream> resolveStream(
    Track track, {
    bool preferProgressive = false,
  }) async {
    final entry = files[track.id];
    if (entry == null || !await File(entry.path).exists()) {
      throw const ScUnplayable('Missing local file');
    }
    return ResolvedStream(
      url: File(entry.path).uri.toString(),
      isPreview: false,
      protocol: 'file',
    );
  }

  @override
  Future<LikesPage> trackLikes(
    int userId, {
    String? nextHref,
    int limit = 100,
  }) async => LikesPage(
    items: [
      for (final e in _liked.entries)
        if (files.containsKey(e.key))
          LikedTrack(
            files[e.key]!.track,
            DateTime.fromMillisecondsSinceEpoch(e.value),
          ),
    ],
  );
  Future<void> _set(int id, bool liked) async {
    try {
      await load();
    } catch (_) {
      throw const ScChanged('Could not read local likes');
    }
    final old = _liked[id];
    if (liked) {
      _liked[id] = DateTime.now().millisecondsSinceEpoch;
    } else {
      _liked.remove(id);
    }
    try {
      await persist();
    } catch (_) {
      if (old == null) {
        _liked.remove(id);
      } else {
        _liked[id] = old;
      }
      throw const ScChanged('Could not save local likes');
    }
  }

  @override
  Future<void> like(int userId, int trackId) => _set(trackId, true);
  @override
  Future<void> unlike(int userId, int trackId) => _set(trackId, false);
  @override
  Future<List<Playlist>> playlists(int userId) async => [
    for (final root in roots) _folder(root),
  ];
  Playlist _folder(String root) {
    final ids = _folders[root] ?? const <int>[];
    return Playlist(
      id: fileId(root),
      title: p.basename(root),
      artworkUrl: ids.isEmpty ? null : files[ids.first]?.track.artworkUrl,
      trackCount: ids.length,
      trackIds: ids,
    );
  }

  @override
  Future<PlaylistPage> playlist(int id) async {
    final pl = (await playlists(0)).firstWhere((e) => e.id == id);
    return PlaylistPage(
      playlist: pl,
      tracks: [for (final id in pl.trackIds) files[id]!.track],
    );
  }

  @override
  Future<List<Object>> discover(
    String query,
    String kind, {
    int offset = 0,
  }) async {
    final q = query.toLowerCase();
    final a = tracks;
    final Iterable<Object> results = switch (kind) {
      'users' =>
        a
            .map((e) => e.artistName)
            .toSet()
            .where((s) => s.toLowerCase().contains(q))
            .map((s) => ScUser(id: fileId(s), username: s)),
      'playlists' => (await playlists(
        0,
      )).where((e) => e.title.toLowerCase().contains(q)),
      _ => a.where(
        (e) => ('${e.title} ${e.artistName}').toLowerCase().contains(q),
      ),
    };
    return results.skip(offset).take(40).toList();
  }

  @override
  Future<List<Track>> artistTracks(
    int id,
    String? url, {
    int offset = 0,
  }) async => tracks
      .where((e) => fileId(e.artistName) == id)
      .skip(offset)
      .take(40)
      .toList();
  @override
  Future<List<Track>> related(int trackId, {int limit = 20}) async => [];
}
