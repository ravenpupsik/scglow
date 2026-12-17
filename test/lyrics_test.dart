import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scglow/app/lyrics_controller.dart';
import 'package:scglow/core/json_store.dart';
import 'package:scglow/core/lyrics.dart';
import 'package:scglow/core/models.dart';

const wordLyrics = '''
version: "1.0"
lines:
  - text: "First second"
    start_ms: 1000
    end_ms: 3000
    words:
      - text: "First "
        start_ms: 1000
        end_ms: 1700
      - text: "second"
        start_ms: 2000
        end_ms: 3000
  - text: "Next line"
    start_ms: 4000
''';

void main() {
  test('prefers timed words and keeps line timing for other rows', () {
    final lyrics = TrackLyrics.fromRecord({
      'lyricsfile': wordLyrics,
      'syncedLyrics': '[00:01.00]Fallback',
    })!;
    expect(lyrics.lines.map((line) => line.text), [
      'First second',
      'Next line',
    ]);
    expect(lyrics.lines.first.wordAt(1500), 0);
    expect(lyrics.lines.first.wordAt(1850), -1);
    expect(lyrics.lines.first.wordAt(2200), 1);
    expect(lyrics.lines.last.words, isEmpty);
  });

  test('falls back to offset LRC, plain text, or no lyrics', () {
    final lyrics = TrackLyrics.fromRecord({
      'lyricsfile': 'version: broken',
      'syncedLyrics': '[offset:+100]\n[00:04.20][00:07.2]A line\n[00:02]First',
    })!;
    expect(lyrics.lines.map((line) => line.startMs), [2100, 4300, 7300]);
    final enhanced = TrackLyrics.fromRecord({
      'syncedLyrics': '[00:01.00]<00:01.00>One <00:02.00>two<00:03.00>',
    })!;
    expect(enhanced.lines.single.wordAt(2500), 1);
    expect(enhanced.lines.single.wordAt(3100), -1);
    expect(
      TrackLyrics.fromRecord({'plainLyrics': 'Plain\n\nText'})!.plain,
      'Plain\n\nText',
    );
    expect(
      TrackLyrics.fromRecord({'instrumental': true, 'plainLyrics': 'Ignored'}),
      isNull,
    );
  });

  test(
    'keeps version tags, rejects wrong duration, and reuses a cached match',
    () async {
      final store = MemoryJsonStore();
      const track = Track(
        id: 1,
        title: 'Performer — Test (Remix) (prod. Someone)',
        artist: 'Uploader',
        durationMs: 180000,
      );
      final attempts = <String>[];
      final client = MockClient((request) async {
        final title = request.url.queryParameters['track_name']!;
        final artist = request.url.queryParameters['artist_name']!;
        attempts.add(title);
        if (artist == 'Uploader') return http.Response('', 404);
        return http.Response(
          jsonEncode({
            'trackName': title,
            'artistName': artist,
            'duration': 181,
            'plainLyrics': 'Found',
          }),
          200,
        );
      });
      final key = LyricsRepository.keyOf(track);
      final repository = LyricsRepository(client, store: store);
      expect((await repository.load(key))?.plain, 'Found');
      expect(attempts, hasLength(3));
      expect(attempts.last, 'Test (Remix)');
      final offline = LyricsRepository(
        MockClient((_) async => throw StateError('cache miss')),
        store: store,
      );
      expect((await offline.load(key))?.plain, 'Found');
      final wrong = LyricsRepository(
        MockClient(
          (request) async => http.Response(
            jsonEncode({
              'trackName': request.url.queryParameters['track_name'],
              'artistName': request.url.queryParameters['artist_name'],
              'duration': 205,
              'plainLyrics': 'Wrong',
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          ),
        ),
      );
      expect(await wrong.load(key), isNull);
    },
  );

  test(
    'late results cannot restore lyrics from a previous track or Focus session',
    () async {
      final pending = Completer<http.Response>();
      final controller = LyricsController(
        LyricsRepository(
          MockClient((request) async {
            if (request.url.queryParameters['track_name'] == 'Old') {
              return pending.future;
            }
            return http.Response('', 404);
          }),
        ),
      );
      controller.sync(
        const Track(id: 1, title: 'Old', artist: 'Band', durationMs: 5000),
      );
      controller.sync(
        const Track(id: 2, title: 'New', artist: 'Band', durationMs: 5000),
      );
      controller.sync(null);
      pending.complete(
        http.Response(
          jsonEncode({
            'trackName': 'Old',
            'artistName': 'Band',
            'duration': 5,
            'plainLyrics': 'Old text',
          }),
          200,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(controller.lyrics, isNull);
      expect(controller.isOpen, isFalse);
      controller.dispose();
    },
  );
}
