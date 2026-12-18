import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:path/path.dart' as p;

import 'models.dart';

typedef Entry = ({String title, String artist, String location});
typedef MatchResult = ({
  List<Track> tracks,
  int missing,
  int duplicates,
  List<Entry> unmatched,
});

abstract final class PlaylistExchange {
  static const formats = ['m3u', 'csv', 'json'];
  static String encode(
    List<Track> tracks,
    String format,
    String Function(Track) location,
  ) {
    final rows = [
      for (final t in tracks) [t.title, t.artistName, location(t)],
    ];
    switch (format) {
      case 'm3u':
        final out = StringBuffer('#EXTM3U\n');
        String clean(String v) => v.replaceAll(RegExp(r'[\r\n]'), ' ');
        for (final t in tracks) {
          final path = location(t);
          if (path.isEmpty) throw const FormatException('Missing source');
          out.writeln(
            '#EXTINF:${t.durationMs ~/ 1000},${clean(t.artistName)} - ${clean(t.title)}',
          );
          out.writeln(clean(path));
        }
        return out.toString();
      case 'csv':
        String safe(String v) =>
            RegExp(r'^[=+@\-\t\r]').hasMatch(v) ? "'$v" : v;
        return const ListToCsvConverter().convert([
          ['title', 'artist', 'location'],
          for (final row in rows) row.map(safe).toList(),
        ]);
      case 'json':
        return const JsonEncoder.withIndent('  ').convert([
          for (final row in rows)
            {'title': row[0], 'artist': row[1], 'location': row[2]},
        ]);
      default:
        throw const FormatException();
    }
  }

  static List<Entry> decode(String raw, String ext, String folder) {
    raw = raw.replaceFirst(RegExp('^\ufeff'), '');
    if (ext == 'm3u' || ext == 'm3u8') {
      final list = <Entry>[];
      String label = '';
      for (final line in const LineSplitter().convert(raw)) {
        final s = line.trim();
        if (s.startsWith('#EXTINF:')) {
          label = s.substring(s.indexOf(',') + 1);
          continue;
        }
        if (s.isEmpty || s.startsWith('#')) continue;
        final parts = (label.isEmpty ? p.basenameWithoutExtension(s) : label)
            .split(' - ');
        list.add((
          title: parts.length > 1 ? parts.skip(1).join(' - ') : parts.first,
          artist: parts.length > 1 ? parts.first : '',
          location: s.contains('://') ? s : p.normalize(p.join(folder, s)),
        ));
        label = '';
      }
      return list;
    }
    final Iterable<Map> maps;
    if (ext == 'json') {
      final data = jsonDecode(raw);
      maps = ((data is Map ? data['tracks'] : data) as List).cast<Map>();
    } else if (ext == 'csv') {
      final rows = const CsvToListConverter(
        eol: '\n',
        shouldParseNumbers: false,
      ).convert(raw.replaceAll('\r\n', '\n'));
      final headers = rows.first
          .map((e) => e.toString().trim().toLowerCase())
          .toList();
      maps = rows
          .skip(1)
          .map(
            (r) => {
              for (var i = 0; i < headers.length && i < r.length; i++)
                headers[i]: r[i],
            },
          );
    } else {
      throw const FormatException();
    }
    return [
      for (final r in maps)
        (
          title: (r['title'] ?? r['track name'] ?? r['name'] ?? '').toString(),
          artist: (r['artist'] ?? r['artist name(s)'] ?? r['artist name'] ?? '')
              .toString(),
          location: (r['location'] ?? r['path'] ?? r['url'] ?? '').toString(),
        ),
    ];
  }

  static MatchResult match(
    List<Entry> entries,
    List<Track> tracks,
    String Function(Track) location,
  ) {
    String key(String v) => v.trim().toLowerCase();
    final links = <String, Track>{};
    final names = <String, Track?>{};
    for (final t in tracks) {
      final link = location(t);
      if (link.isNotEmpty) links[key(link)] = t;
      for (final name in [
        key(t.title),
        '${key(t.title)}\u0000${key(t.artistName)}',
      ]) {
        names[name] = names.containsKey(name) ? null : t;
      }
    }
    final unmatched = <Entry>[];
    int duplicates = 0;
    final found = <int, Track>{};
    for (final e in entries) {
      final t =
          links[key(e.location)] ??
          names[e.artist.isEmpty
              ? key(e.title)
              : '${key(e.title)}\u0000${key(e.artist)}'];
      if (t == null) {
        unmatched.add(e);
      } else if (found.containsKey(t.id)) {
        duplicates++;
      } else {
        found[t.id] = t;
      }
    }
    return (
      tracks: found.values.toList(),
      missing: unmatched.length,
      unmatched: unmatched,
      duplicates: duplicates,
    );
  }
}
