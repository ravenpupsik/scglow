import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:yaml/yaml.dart';

import 'json_store.dart';
import 'models.dart';

class LyricWord {
  const LyricWord(this.text, this.startMs, this.endMs);

  final String text;
  final int startMs;
  final int? endMs;
}

class LyricLine {
  const LyricLine(this.text, this.startMs, {this.endMs, this.words = const []});

  final String text;
  final int startMs;
  final int? endMs;
  final List<LyricWord> words;

  int wordAt(int positionMs) {
    for (var i = words.length - 1; i >= 0; i--) {
      final word = words[i];
      final end =
          word.endMs ?? (i + 1 < words.length ? words[i + 1].startMs : endMs);
      if (word.startMs <= positionMs && (end == null || positionMs < end)) {
        return i;
      }
    }
    return -1;
  }
}

class TrackLyrics {
  const TrackLyrics(this.lines, this.plain);

  final List<LyricLine> lines;
  final String plain;

  String? timedLine(int ms) {
    var first = 0, end = lines.length;
    while(first < end){
      final mid = (first + end) ~/ 2;
      if(lines[mid].startMs <= ms) {
        first = mid + 1;
      } else {
        end = mid;
      }
    }
    if(first == 0) return null;
    final line = lines[first - 1];
    if(line.endMs != null && ms >= line.endMs!) return null;
    return line.text.trim().isEmpty ? null : line.text;
  }

  static TrackLyrics? fromRecord(Map<String, dynamic> record) {
    if (record['instrumental'] == true) return null;
    final lyricsfile = record['lyricsfile'];
    Map? document;
    if (lyricsfile is String && lyricsfile.length <= 256 * 1024) {
      try {
        final yaml = loadYaml(lyricsfile);
        if (yaml is Map && yaml['version'] == '1.0') document = yaml;
      } catch (_) {
        // A malformed export can still include usable LRC or plain lyrics.
      }
    }
    final metadata = document?['metadata'];
    if (metadata is Map && metadata['instrumental'] == true) return null;

    var lines = _yamlLines(document?['lines']);
    if (lines.isEmpty && record['syncedLyrics'] is String) {
      lines = _lrcLines(record['syncedLyrics'] as String);
    }
    final plain = [document?['plain'], record['plainLyrics']]
        .whereType<String>()
        .map((text) => text.trim())
        .firstWhere((text) => text.isNotEmpty, orElse: () => '');
    if (!lines.any((line) => line.text.trim().isNotEmpty)) lines = [];
    if (lines.isEmpty && plain.isEmpty) return null;
    final ordered = lines.indexed.toList()
      ..sort((a, b) {
        final byTime = a.$2.startMs.compareTo(b.$2.startMs);
        return byTime == 0 ? a.$1.compareTo(b.$1) : byTime;
      });
    return TrackLyrics(
      List.unmodifiable(ordered.map((entry) => entry.$2)),
      plain,
    );
  }

  static List<LyricLine> _yamlLines(Object? value) {
    if (value is! List) return [];
    final lines = <LyricLine>[];
    for (final row in value.take(600)) {
      if (row is! Map) continue;
      final text = row['text'];
      final start = row['start_ms'];
      if (text is! String || start is! int || start < 0) continue;
      final end = _end(row['end_ms'], start);
      final words = <LyricWord>[];
      final segments = row['words'];
      if (segments is List && segments.length <= 300) {
        for (final segment in segments) {
          if (segment is! Map) break;
          final word = segment['text'];
          final at = segment['start_ms'];
          if (word is! String ||
              at is! int ||
              at < start ||
              (end != null && at >= end) ||
              (words.isNotEmpty && at < words.last.startMs)) {
            break;
          }
          words.add(LyricWord(word, at, _end(segment['end_ms'], at)));
        }
        if (words.length != segments.length ||
            words.map((word) => word.text).join().trim() != text.trim()) {
          words.clear();
        }
      }
      lines.add(
        LyricLine(text, start, endMs: end, words: List.unmodifiable(words)),
      );
    }
    return lines;
  }

  static int? _end(Object? value, int start) =>
      value is int && value > start ? value : null;

  static final _lineTime = RegExp(r'^\[(\d{1,4}):(\d{2})(?:[.:](\d{1,3}))?\]');
  static final _wordTime = RegExp(r'<(\d{1,4}):(\d{2})(?:[.:](\d{1,3}))?>');
  static final _lrcOffset = RegExp(
    r'^\[offset:\s*([+-]?\d+)\]',
    multiLine: true,
    caseSensitive: false,
  );

  static int _time(Match match) =>
      int.parse(match[1]!) * 60000 +
      int.parse(match[2]!) * 1000 +
      int.parse((match[3] ?? '').padRight(3, '0'));

  static List<LyricLine> _lrcLines(String lrc) {
    final offset = int.tryParse(_lrcOffset.firstMatch(lrc)?[1] ?? '') ?? 0;
    final lines = <LyricLine>[];
    for (final raw in const LineSplitter().convert(lrc)) {
      var body = raw.trimLeft();
      final times = <int>[];
      for (
        var tag = _lineTime.firstMatch(body);
        tag != null;
        tag = _lineTime.firstMatch(body)
      ) {
        times.add((_time(tag) + offset).clamp(0, 3600000));
        body = body.substring(tag.end);
      }
      if (times.isEmpty) continue;
      final marks = _wordTime.allMatches(body).toList();
      final words = <LyricWord>[];
      for (var i = 0; i < marks.length; i++) {
        final next = i + 1 < marks.length ? marks[i + 1] : null;
        final word = body.substring(marks[i].end, next?.start ?? body.length);
        final start = (_time(marks[i]) + offset).clamp(0, 3600000);
        final end = next == null ? null : _end(_time(next) + offset, start);
        if (word.isNotEmpty) words.add(LyricWord(word, start, end));
      }
      final text = body.replaceAll(_wordTime, '').trim();
      final wordSync =
          times.length == 1 &&
              words.map((word) => word.text).join().trim() == text
          ? List<LyricWord>.unmodifiable(words)
          : const <LyricWord>[];
      for (final time in times) {
        lines.add(LyricLine(text, time, words: wordSync));
        if (lines.length == 600) return lines;
      }
    }
    return lines;
  }
}

typedef LyricsTrackKey = ({
  int id,
  String title,
  String artist,
  int durationMs,
});

class LyricsRepository {
  LyricsRepository(this._client, {JsonStore? store}) : _store = store;

  final http.Client _client;
  final JsonStore? _store;
  final _pending = <LyricsTrackKey, Future<TrackLyrics?>>{};
  final _cache = <LyricsTrackKey, (DateTime, TrackLyrics?)>{};
  DateTime? _backoffUntil;

  static LyricsTrackKey keyOf(Track track) => (
    id: track.id,
    title: track.title,
    artist: track.artistName,
    durationMs: track.durationMs,
  );

  Future<TrackLyrics?> load(LyricsTrackKey key) async {
    final cached = _cache[key];
    if (cached != null && DateTime.now().isBefore(cached.$1)) return cached.$2;
    return _pending.putIfAbsent(key, () async {
      try {
        return await _lookup(key);
      } on Exception {
        return null;
      } finally {
        _pending.remove(key);
      }
    });
  }

  Future<TrackLyrics?> _lookup(LyricsTrackKey key) async {
    if (key.durationMs <= 0 || key.durationMs > 3600000) return null;
    final signature = sha256.convert(
      utf8.encode(jsonEncode([key.title, key.artist, key.durationMs])),
    );
    final name = '${key.id}-${signature.toString().substring(0, 16)}';
    final saved = await _store?.read(name);
    final now = DateTime.now();
    if (saved != null) {
      final expiresMs = saved['expires'];
      final record = saved['record'];
      if (expiresMs is int &&
          expiresMs > now.millisecondsSinceEpoch &&
          record is Map<String, dynamic>) {
        final lyrics = TrackLyrics.fromRecord(record);
        if (lyrics != null) {
          _remember(
            key,
            DateTime.fromMillisecondsSinceEpoch(expiresMs),
            lyrics,
          );
          return lyrics;
        }
      }
    }
    if (_backoffUntil?.isAfter(now) ?? false) return null;

    final roundedSeconds = (key.durationMs / 1000).round().clamp(1, 3600);
    final title = key.title.trim();
    final artist = key.artist.trim();
    final divider = RegExp(r'\s+[-–—]\s+').firstMatch(title);
    final candidates = <(String, String)>{
      (artist, title),
      (artist, _cleanTitle(title)),
      if (divider != null)
        (
          title.substring(0, divider.start).trim(),
          _cleanTitle(title.substring(divider.end)),
        ),
    };
    for (final (artist, title) in candidates) {
      if (artist.isEmpty || title.isEmpty) continue;
      final response = await _client
          .get(
            Uri.https('lrclib.net', '/api/get', {
              'track_name': title,
              'artist_name': artist,
              'duration': '$roundedSeconds',
            }),
            headers: const {
              'User-Agent': 'scglow (https://github.com/ravenpupsik/scglow)',
            },
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 404) continue;
      if (response.statusCode == 429) {
        final retry = int.tryParse(response.headers['retry-after'] ?? '') ?? 60;
        _backoffUntil = DateTime.now().add(
          Duration(seconds: retry.clamp(1, 3600)),
        );
        return null;
      }
      if (response.statusCode != 200 || response.bodyBytes.length > 512 * 1024) {
        return null;
      }
      final record = jsonDecode(utf8.decode(response.bodyBytes));
      if (record is! Map<String, dynamic> ||
          !_matches(record, title, artist, roundedSeconds)) {
        continue;
      }
      if (record['instrumental'] == true) {
        _remember(key, now.add(const Duration(minutes: 20)), null);
        return null;
      }
      final lyrics = TrackLyrics.fromRecord(record);
      if (lyrics == null) continue;
      final expires = now.add(const Duration(days: 14));
      _remember(key, expires, lyrics);
      try {
        await _store?.write(name, {
          'expires': expires.millisecondsSinceEpoch,
          'record': record,
        });
      } on Exception {
        // Playback can use the in-memory result even if persistence fails.
      }
      return lyrics;
    }
    _remember(key, now.add(const Duration(minutes: 20)), null);
    return null;
  }

  bool _matches(
    Map<String, dynamic> record,
    String title,
    String artist,
    int seconds,
  ) {
    final duration = record['duration'];
    final trackName = record['trackName'] ?? record['name'];
    final artistName = record['artistName'];
    return duration is num &&
        (duration - seconds).abs() <= 2 &&
        trackName is String &&
        artistName is String &&
        _compare(trackName) == _compare(title) &&
        _compare(artistName) == _compare(artist);
  }

  void _remember(LyricsTrackKey key, DateTime expires, TrackLyrics? lyrics) {
    _cache.remove(key);
    _cache[key] = (expires, lyrics);
    if (_cache.length > 64) _cache.remove(_cache.keys.first);
  }

  static String _cleanTitle(String title) => title
      .replaceAll(
        RegExp(
          r'\s*(?:\(prod\.?\s+[^)]*\)|\[prod\.?\s+[^\]]*\]|\((?:official audio|official video)\)|\[(?:official audio|official video)\])\s*$',
          caseSensitive: false,
        ),
        '',
      )
      .trim();

  static String _compare(String value) =>
      value.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
}
