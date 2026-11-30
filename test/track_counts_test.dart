import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scglow/app/track_details.dart';
import 'package:scglow/core/client_id_provider.dart';
import 'package:scglow/core/diag_log.dart';
import 'package:scglow/core/models.dart';
import 'package:scglow/core/sc_api.dart';
import 'package:scglow/core/storage.dart';
import 'package:scglow/ui/format.dart';

void main() {
  test('formatCount groups thousands and millions', () {
    expect(formatCount(null), '—');
    expect(formatCount(0), '0');
    expect(formatCount(999), '999');
    expect(formatCount(1000), '1 тыс.');
    expect(formatCount(1234), '1,2 тыс.');
    expect(formatCount(12000), '12 тыс.');
    expect(formatCount(12300), '12,3 тыс.');
    expect(formatCount(34000), '34 тыс.');
    expect(formatCount(2100), '2,1 тыс.');
    expect(formatCount(123456), '123,5 тыс.');
    expect(formatCount(999949), '999,9 тыс.');
    expect(formatCount(1000000), '1 млн');
    expect(formatCount(1200000), '1,2 млн');
    expect(formatCount(1234567), '1,2 млн');
  });

  test('artistName follows publisher_metadata, else username', () {
    final label = Track.fromJson({
      'id': 1,
      'title': 'Song',
      'duration': 1000,
      'permalink_url': 'https://soundcloud.com/night-label/song',
      'publisher_metadata': {'artist': 'Nia Vale'},
      'user': {
        'username': 'Night Label',
        'permalink_url': 'https://soundcloud.com/night-label',
      },
      'playback_count': 1200000,
      'likes_count': 34000,
      'reposts_count': 2100,
    });
    expect(label.artist, 'Nia Vale');
    expect(label.artistName, 'Nia Vale');
    expect(label.uploaderUrl, 'https://soundcloud.com/night-label');
    expect(label.permalinkUrl, 'https://soundcloud.com/night-label/song');
    expect(label.plays, 1200000);
    expect(label.likes, 34000);
    expect(label.reposts, 2100);
    expect(label.countsMissing, isFalse);

    final fallback = Track.fromJson({
      'id': 2,
      'title': 'Demo',
      'duration': 1000,
      'publisher_metadata': {'artist': ''},
      'user': {'username': 'Night Label'},
    });
    expect(fallback.artist, 'Night Label');
    expect(fallback.artistName, 'Night Label');
    expect(fallback.uploaderUrl, isNull);
  });

  test('missing counts stay null and zero stays zero', () {
    final hidden = Track.fromJson({
      'id': 3,
      'title': 'Hidden',
      'duration': 1000,
      'user': {'username': 'Someone'},
      'playback_count': null,
    });
    expect(hidden.plays, isNull);
    expect(hidden.likes, isNull);
    expect(hidden.reposts, isNull);
    expect(hidden.countsMissing, isTrue);
    expect(formatCount(hidden.plays), '—');
    expect(hidden.toJson().containsKey('playback_count'), isFalse);

    final zero = Track.fromJson({
      'id': 4,
      'title': 'Zero',
      'duration': 1000,
      'user': {'username': 'Someone', 'permalink_url': 'https://soundcloud.com/someone'},
      'playback_count': 0,
      'likes_count': 0.0,
      'reposts_count': 12.2,
    });
    expect(zero.plays, 0);
    expect(zero.likes, 0);
    expect(zero.reposts, 12);
    expect(zero.countsMissing, isFalse);
    expect(formatCount(zero.plays), '0');

    final again = Track.fromJson(zero.toJson());
    expect(again.plays, 0);
    expect(again.likes, 0);
    expect(again.reposts, 12);
    expect(again.uploaderUrl, 'https://soundcloud.com/someone');
    expect(again.artistName, 'Someone');
    expect(again.artist, again.artistName);
  });

  test('artistName stays aligned with artist for existing constructors', () {
    const track = Track(id: 1, title: 't', artist: 'Mira', durationMs: 1);
    expect(track.artistName, 'Mira');
    expect(track.uploaderUrl, isNull);
    expect(track.countsMissing, isTrue);
  });

  test('a thinner payload keeps counts already fetched', () {
    final full = Track(
      id: 8,
      title: 'Song',
      artist: 'Nia Vale',
      artistName: 'Nia Vale',
      durationMs: 1000,
      uploaderUrl: 'https://soundcloud.com/nia',
      plays: 5,
      likes: 1,
      reposts: 0,
    );
    final thin = Track(id: 8, title: 'Song', artist: 'Nia Vale', durationMs: 1000);
    final kept = thin.preservingCountsFrom(full);
    expect(kept.plays, 5);
    expect(kept.likes, 1);
    expect(kept.reposts, 0);
    expect(kept.uploaderUrl, 'https://soundcloud.com/nia');

    final zero = Track(
      id: 8,
      title: 'Song',
      artist: 'Nia Vale',
      durationMs: 1000,
      plays: 0,
      likes: 0,
      reposts: 0,
    );
    expect(zero.preservingCountsFrom(full).plays, 0);
  });

  test('ensureFull fetches hidden counts once and details.of does not', () async {
    final logDir = Directory.systemTemp.createTempSync('scglow_counts');
    DiagLog.pathOverride = '${logDir.path}${Platform.pathSeparator}scglow.log';
    addTearDown(() {
      DiagLog.pathOverride = null;
      logDir.deleteSync(recursive: true);
    });

    var trackHits = 0;
    final store = MemoryKeyValueStore();
    await store.write('client_id', 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa1');
    final client = MockClient((r) async {
      if (r.url.path == '/tracks/7') {
        trackHits++;
        return http.Response(
          jsonEncode({
            'id': 7,
            'title': 'Song',
            'duration': 1000,
            'publisher_metadata': {'artist': 'Nia Vale'},
            'user': {
              'username': 'Night Label',
              'permalink_url': 'https://soundcloud.com/night-label',
            },
            'playback_count': 1000,
            'likes_count': 0,
            'reposts_count': 5,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (r.url.path.endsWith('/comments')) {
        return http.Response(
          jsonEncode({'collection': [], 'next_href': null}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (r.url.path.endsWith('/related')) {
        return http.Response(
          jsonEncode({'collection': []}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('', 404);
    });
    final api = ScApi(
      client: client,
      clientId: ClientIdProvider(client: client, store: store),
      readToken: () async => 'tok',
      minGap: Duration.zero,
    );
    final details = TrackDetailsController(api: api, onAuthProblem: (_, _) {});
    final seen = <Track>[];
    details.onResolved = seen.add;

    final thin = Track(id: 7, title: 'Song', artist: 'Night Label', durationMs: 1000);
    final loaded = details.of(thin);
    for (var i = 0; i < 20 && loaded.related == null && loaded.error == null; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(trackHits, 0, reason: 'opening details alone does not fetch counts');

    await details.ensureFull(thin);
    expect(trackHits, 1);
    expect(seen, hasLength(1));
    expect(seen.single.artistName, 'Nia Vale');
    expect(seen.single.artist, 'Nia Vale');
    expect(seen.single.uploaderUrl, 'https://soundcloud.com/night-label');
    expect(seen.single.plays, 1000);
    expect(seen.single.likes, 0);
    expect(seen.single.reposts, 5);

    await details.ensureFull(thin);
    expect(trackHits, 1, reason: 'a stale copy republishes the cached track');
    expect(seen, hasLength(2));
    await details.ensureFull(seen.last);
    expect(trackHits, 1);
    expect(seen, hasLength(2));

    final counted = Track(
      id: 9,
      title: 'Zero',
      artist: 'a',
      durationMs: 1,
      plays: 0,
      likes: null,
      reposts: null,
    );
    await details.ensureFull(counted);
    expect(trackHits, 1, reason: 'a real zero is not a missing count');
  });
}
