import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scglow/app/collection.dart';
import 'package:scglow/app/listening_stats.dart';
import 'package:scglow/app/search_index.dart';
import 'package:scglow/app/ui_state.dart';
import 'package:scglow/core/json_store.dart';
import 'package:scglow/core/models.dart';
import 'package:scglow/player/play_queue.dart';
import 'package:scglow/player/player_controller.dart';
import 'package:scglow/ui/widgets/art_image.dart';

import 'previews/preview_test.dart' as pv;
import 'support/fakes.dart';

void main() {
  test(
    'calendar range, distinct artists, paused and cleared history',
    () async {
      final col = Collection(MemoryJsonStore());
      await col.open(7);
      final now = DateTime(2026, 12, 1, 12);
      void add(int day, int id) => col.listen(
        track(id, artist: id == 1 ? 'Mira' : 'MIRA'),
        at: DateTime(2026, 12, day).millisecondsSinceEpoch,
      );
      add(-6, 3);
      add(-5, 2);
      add(1, 1);
      add(1, 1);
      col.recording = false;
      add(1, 4);
      final week = ListeningStats(col, days: 7, now: now);
      expect(week.daily, [1, 0, 0, 0, 0, 0, 2]);
      expect(week.artists.single.plays, 3);
      expect(week.tracks.first.track.id, 1);
      expect(ListeningStats(col, days: 30, now: now).total, 4);
      col.clearHistory();
      expect(ListeningStats(col, days: 30, now: now).total, 0);
    },
  );

  test('search includes publisher names and Russian е/ё', () {
    final index = SearchIndex([
      const Track(
        id: 1,
        title: 'Жёлтый',
        artist: 'label',
        artistName: 'Море',
        durationMs: 10,
      ),
      track(2, title: 'Желтый'),
    ]);
    expect(index.search('моРЕ желтый').single.id, 1);
    expect(index.matches('жёлтый').take(1), hasLength(1));
    expect(SearchIndex.otherLayout('рфкищк'), 'harbor');
    expect(SearchIndex.otherLayout('vjht'), 'море');
  });

  test('shuffle, clear and undo keep a second occurrence of a track', () {
    final q = PlayQueue()..setTracks([track(1), track(2), track(1), track(2)]);
    q.setShuffle(true);
    q.setShuffle(false);
    expect(q.upNext.map((t) => t.id), [2, 1, 2]);
    q.restoreUpNext(q.clearUpNext());
    final undo = q.removeUpcoming(1)!;
    expect(q.upNext.map((t) => t.id), [2, 2]);
    expect(undo(), isTrue);
    expect(undo(), isFalse);
    expect(q.upNext.map((t) => t.id), [2, 1, 2]);
    final stale = q.removeUpcoming(0)!;
    q.setTracks([track(9)]);
    expect(stale(), isFalse);
    expect(q.items.single.id, 9);
  });

  testWidgets('timer pauses, wins over repeat one, and cancels on stop', (
    tester,
  ) async {
    final b = FakeBackend();
    var now = DateTime(2026);
    final p = PlayerController(
      backend: b,
      clock: () => now,
      resolveStream: (t, {preferProgressive = false}) async =>
          ResolvedStream(url: 'u${t.id}', isPreview: false),
      onAuthProblem: (_, _) {},
    );
    await p.playTracks([track(1), track(2)]);
    await tester.pump();
    p.sleep.start(const Duration(minutes: 5));
    now = now.add(const Duration(minutes: 6));
    await tester.pump(const Duration(seconds: 1));
    expect(p.sleep.active, isFalse);
    expect(p.playing, isFalse);
    await p.togglePlay();
    await tester.pump();
    p.queue.repeat = LoopMode.one;
    p.sleep.atTrackEnd();
    b.finish();
    await tester.pump();
    expect(p.sleep.active, isFalse);
    expect(p.playing, isFalse);
    expect(p.current!.id, 1);
    expect(b.seeks, isEmpty);
    p.sleep.start(const Duration(minutes: 5));
    await p.stop();
    expect(p.sleep.active, isFalse);
    p.dispose();
  });

  testWidgets('a late stream cannot restart playback after timer expiry', (
    tester,
  ) async {
    final b = FakeBackend();
    final delayed = Completer<ResolvedStream>();
    var now = DateTime(2026);
    final p = PlayerController(
      backend: b,
      clock: () => now,
      resolveStream: (t, {preferProgressive = false}) => delayed.future,
      onAuthProblem: (_, _) {},
    );
    final pending = p.playTracks([track(1, ms: 240000)]);
    p.sleep.start(const Duration(minutes: 1));
    now = now.add(const Duration(minutes: 2));
    await tester.pump(const Duration(seconds: 1));
    delayed.complete(ResolvedStream(url: 'preview', isPreview: true));
    await pending;
    await tester.pump();
    expect(p.playing, isFalse);
    await p.seek(const Duration(minutes: 2));
    expect(b.seeks.last, const Duration(seconds: 30));
    p.dispose();
  });

  group('Windows listening tools', () {
    setUpAll(() async {
      await pv.loadFonts();
      Directory(pv.out).createSync(recursive: true);
      for (final file in Directory(
        'test/previews/covers',
      ).listSync().whereType<File>()) {
        pv.covers[file.uri.pathSegments.last.split('.').first] = file
            .readAsBytesSync();
      }
      ArtCache.override = (url) => MemoryImage(
        pv.covers[RegExp(r'artworks-([a-z]+)-').firstMatch(url)?.group(1)] ??
            pv.covers['harbor']!,
      );
    });

    Future<void> shortcut(
      WidgetTester t,
      LogicalKeyboardKey key, {
      bool shift = false,
    }) async {
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      if (shift) await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await t.sendKeyEvent(key);
      if (shift) await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await pv.settle(t);
    }

    Future<void> query(WidgetTester t, String text) async {
      await shortcut(t, LogicalKeyboardKey.keyK);
      await t.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        text,
      );
      await t.pump();
    }

    testWidgets('quick play, queue, undo and save as playlist', (t) async {
      final h = await pv.boot(t, ThemeMode.dark, size: const Size(1100, 720));
      await t.runAsync(() => h.playHarbor());
      final a = h.services;
      await query(t, 'copper');
      await t.tap(find.byTooltip('Play next').first);
      await pv.settle(t);
      expect(a.player.upNext.first.title, 'Copper Almanac');
      await query(t, 'лшеу');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await pv.settle(t);
      expect(a.player.current!.title, 'Kite Over Minsk');
      expect(a.player.upNext.first.title, 'Copper Almanac');
      a.nav.go(const QueueRoute());
      await pv.settle(t);
      await t.tap(find.byTooltip('Remove from queue').first);
      await t.pump();
      expect(a.player.upNext.first.title, isNot('Copper Almanac'));
      await t.tap(find.text('Undo'));
      await t.pump();
      expect(a.player.upNext.first.title, 'Copper Almanac');
        final upcoming = a.player.upNext.map((t) => t.id).toList();
        await t.tap(find.text('Clear'));
        await t.pump();
        expect(a.player.upNext, isEmpty);
        await t.tap(find.text('Undo'));
        await t.pump();
        expect(a.player.upNext.map((t) => t.id), upcoming);
        await t.tap(find.text('Save queue'));
      await pv.settle(t);
      await t.enterText(find.byType(TextFormField).first, 'My queue');
      await t.tap(find.text('Save'));
      await pv.settle(t);
      expect(
        a.library.collection.shelves.single.ids.first,
        a.player.current!.id,
      );
    });

    testWidgets('Russian stats, quick search and sleep timer', (t) async {
      final h = await pv.boot(t, ThemeMode.dark);
      final a = h.services;
      a.studio.set('language', 2);
      await t.runAsync(() => h.playHarbor());
      final now = DateTime.now();
      for (var day = 6; day >= 0; day--) {
        for (var j = 0; j < [3, 7, 4, 1, 5, 9, 4][day]; j++) {
          a.library.collection.listen(
            a.library.likes[j % 6],
            at: DateTime(
              now.year,
              now.month,
              now.day - day,
            ).millisecondsSinceEpoch,
          );
        }
      }
      await pv.settle(t);
      await query(t, 'статистика');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await pv.settle(t);
      expect(find.text('Топ треков'), findsOneWidget);
      await pv.shootRect(
        t,
        h,
        'stats',
        Rect.fromCenter(center: Offset(640, 400), width: 630, height: 660),
        prefix: 'listen_',
      );
      await t.tap(find.text('30 дней'));
      await t.pump();
      await t.tap(find.text('Топ артистов'));
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await pv.settle(t);
      await shortcut(t, LogicalKeyboardKey.keyT, shift: true);
      await pv.shootRect(
        t,
        h,
        'timer',
        const Rect.fromLTWH(380, 150, 520, 500),
        prefix: 'listen_',
      );
      await t.tap(find.text('Пауза в конце трека'));
      await pv.settle(t);
      expect(a.player.sleep.afterTrack, isTrue);
      await query(t, 'harbor');
      await pv.shootRect(
        t,
        h,
        'palette',
        const Rect.fromLTWH(380, 170, 520, 460),
        prefix: 'listen_',
      );
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await pv.settle(t);
      a.nav.go(const QueueRoute());
      await pv.settle(t);
      await pv.shoot(t, h, 'queue', prefix: 'listen_');
    });
  });
}
