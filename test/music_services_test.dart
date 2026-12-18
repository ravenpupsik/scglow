import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:scglow/app/music_services.dart';
import 'package:scglow/core/json_store.dart';
import 'package:scglow/core/models.dart';
import 'package:scglow/core/playlist_exchange.dart';
import 'package:scglow/ui/top_bar.dart';
import 'package:scglow/ui/widgets/art_image.dart';

import 'previews/preview_test.dart' as pv;

Future<Directory> fixture() async {
  final dir = await Directory.systemTemp.createTemp('scglow-test-');
  final b = ByteData(16044);
  void ascii(int i, String v) => b.buffer.asUint8List().setAll(i, v.codeUnits);
  void n(int i, int v) => b.setUint32(i, v, Endian.little);
  ascii(0, 'RIFF');
  n(4, 16036);
  ascii(8, 'WAVEfmt ');
  n(16, 16);
  n(20, 65537);
  n(24, 8000);
  n(28, 16000);
  n(32, 1048578);
  ascii(36, 'data');
  n(40, 16000);
  for (final title in ['Harbor', 'Sunset', 'Лето']) {
    await File(p.join(dir.path, 'Studio - $title.wav'))
        .writeAsBytes(b.buffer.asUint8List());
  }
  await File(p.join(dir.path, 'Studio - Harbor.lrc'))
      .writeAsString('[00:00.00]Local verse');
  return dir;
}

void main() {
  setUpAll(pv.loadFonts);
  test(
    'rescans reuse tags, notice cover changes and report offline folders',
    () async {
      final dir = await fixture();
      addTearDown(() => dir.delete(recursive: true));
      final provider = LocalMusicProvider(MemoryJsonStore());
      final missing = p.join(dir.path, 'offline');
      await provider.configure([dir.path, p.join(dir.path, '.'), missing]);
      await provider.scan();
      expect(provider.roots, hasLength(2));
      expect(provider.incomplete, {missing});
      expect(provider.folderCount(dir.path), 3);
      await provider.scan();
      expect(provider.reused, 3);
      await File(provider.files.values.first.path).delete();
      await Directory(missing).create();
      await provider.scan();
      expect(provider.incomplete, isEmpty);
      expect(provider.reused, 2);
      expect(provider.tracks, hasLength(2));
      await File(p.join(dir.path, 'cover.jpg')).writeAsBytes([1, 2, 3]);
      await provider.scan();
      expect(provider.reused, 0);
      expect(provider.tracks.first.artworkUrl, startsWith('local-art:'));
    },
  );

  test('a folder change during a scan keeps the latest roots', () async {
    final dir = await fixture();
    addTearDown(() => dir.delete(recursive: true));
    final provider = LocalMusicProvider(MemoryJsonStore());
    await provider.configure([dir.path]);
    final scan = provider.scan();
    await provider.configure([]);
    await scan;
    expect(provider.files, isEmpty);
  });

  test(
    'corrupt local likes do not load partial data or overwrite the store',
    () async {
      final store = MemoryJsonStore();
      const bad = '{"roots":["first"],"likes":{"oops":1}}';
      store.data['local_music'] = bad;
      final provider = LocalMusicProvider(store);
      await expectLater(provider.configure([]), throwsFormatException);
      expect(provider.roots, isEmpty);
      expect(store.data['local_music'], bad);
    },
  );

  test('M3U keeps multi-part titles and exposes unmatched rows', () {
    final entries = PlaylistExchange.decode(
      '#EXTM3U\n#EXTINF:15,Studio - Harbor - Live\nold.wav\nStudio - Missing.wav',
      'm3u',
      '.',
    );
    final result = PlaylistExchange.match(entries, [
      Track(
        id: -1,
        title: 'Harbor - Live',
        artist: 'Studio',
        durationMs: 15000,
      ),
    ], (_) => '');
    expect(result.tracks.single.id, -1);
    expect(result.unmatched.single.title, 'Missing');
  });
  test('scan, local URI, timed lyrics, likes and missing files', () async {
    final dir = await fixture();
    addTearDown(() => dir.delete(recursive: true));
    final store = MemoryJsonStore();
    final provider = LocalMusicProvider(store);
    await provider.configure([dir.path]);
    await provider.scan();
    expect(provider.tracks, hasLength(3));
    final song = provider.tracks.firstWhere((t) => t.title == 'Harbor');
    expect(song.isLocal, isTrue);
    expect((await provider.lyrics(song.id))!.lines.single.text, 'Local verse');
    expect((await provider.playlists(0)).single.trackCount, 3);
    final url = (await provider.resolveStream(song)).url;
    expect(File.fromUri(Uri.parse(url)).existsSync(), isTrue);
    await provider.like(0, song.id);
    final again = LocalMusicProvider(store);
    await again.scan();
    expect((await again.trackLikes(0)).tracks.single.id, song.id);
    await again.configure([]);
    await again.scan();
    await expectLater(again.resolveStream(song), throwsA(anything));
  });
  test('M3U, CSV, JSON keep playlist order and report duplicates', () {
    final tracks = [
      for (final i in [1, 2])
        Track(id: i, title: 'Лето, "$i"', artist: 'Alice', durationMs: 1000),
    ];
    String location(Track t) => 'https://soundcloud.com/example/${t.id}';
    for (final format in PlaylistExchange.formats) {
      final raw = PlaylistExchange.encode(
        [tracks.last, ...tracks],
        format,
        location,
      );
      final data = PlaylistExchange.decode(raw, format, '.');
      final r = PlaylistExchange.match(data, tracks, location);
      expect(r.tracks.map((e) => e.id), [2, 1]);
      expect(r.duplicates, 1);
      expect(r.missing, 0);
    }
  });
  testWidgets(
    'switch libraries, retain source-specific likes and open service manager',
    (tester) async {
      Directory(pv.out).createSync(recursive: true);
      ArtCache.override = (_) => MemoryImage(
        File('test/previews/covers/harbor.png').readAsBytesSync(),
      );
      final h = await pv.boot(tester, ThemeMode.dark);
      final a = h.services;
      final dir = (await tester.runAsync(fixture))!;
      addTearDown(() => dir.delete(recursive: true));
      await tester.runAsync(() async {
        await a.library.sources.files
            .configure([dir.path])
            .timeout(const Duration(seconds: 6));
        await a.switchSource(true).timeout(const Duration(seconds: 8));
      });
      await pv.settle(tester);
      expect(a.library.local, isTrue);
      final before = a.library.sources.files.files;
      await tester.runAsync(() => a.library.refreshOnFocus());
      expect(a.library.sources.files.files, same(before));
      expect(a.library.likes, isEmpty);
      expect(find.text('Harbor'), findsWidgets);
      final track = a.library.allTracks.first;
      await tester.runAsync(() => a.player.playTracks([track]));
      await pv.settle(tester);
      expect(h.backend.opened.last, startsWith('file:'));
      expect(a.library.collection.recent.single.id, track.id);
      await tester.runAsync(
        () => a.library.toggleLike(track).timeout(const Duration(seconds: 6)),
      );
      await pv.settle(tester);
      expect(a.library.likes.single.isLocal, isTrue);
      await tester.tap(find.byType(Wordmark));
      await pv.settle(tester);
      expect(find.text('Playlist transfer'), findsOneWidget);
      expect(find.text('Rescan'), findsOneWidget);
      await pv.shoot(tester, h, 'services', prefix: 'v210_');
      await tester.tapAt(const Offset(8, 200));
      await pv.settle(tester);
      await tester.runAsync(
        () => a.switchSource(false).timeout(const Duration(seconds: 8)),
      );
      await pv.settle(tester);
      expect(a.library.local, isFalse);
      expect(a.library.likes.every((e) => !e.isLocal), isTrue);
    },
  );

  testWidgets('a broken file library still allows returning to SoundCloud', (
    tester,
  ) async {
    final h = await pv.boot(tester, ThemeMode.light);
    final app = h.services;
    final store = app.library.sources.files.store as MemoryJsonStore;
    store.data['local_music'] = '{';
    await tester.runAsync(() => app.switchSource(true));
    await pv.settle(tester);
    await tester.tap(find.byType(Wordmark));
    await pv.settle(tester);
    expect(find.text('Could not read folders'), findsOneWidget);
    await tester.tap(find.text('SoundCloud'));
    await pv.settle(tester);
    expect(app.library.local, isFalse);
    expect(store.data['local_music'], '{');
  });
}
