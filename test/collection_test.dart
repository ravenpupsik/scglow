import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scglow/app/collection.dart';
import 'package:scglow/app/ui_state.dart';
import 'package:scglow/core/models.dart';
import 'package:scglow/core/json_store.dart';
import 'package:scglow/ui/widgets/art_image.dart';
import 'package:scglow/ui/widgets/track_row.dart';
import 'package:scglow/ui/widgets/track_menu.dart';
import 'package:scglow/ui/top_bar.dart';

import 'previews/preview_test.dart' as pv;

void main() {
  setUpAll(() async {
    await pv.loadFonts();
    Directory(pv.out).createSync(recursive: true);
    for (final f in Directory(
      'test/previews/covers',
    ).listSync().whereType<File>()) {
      pv.covers[f.uri.pathSegments.last.split('.').first] = f.readAsBytesSync();
    }
    ArtCache.override = (u) => MemoryImage(
      pv.covers[RegExp(r'artworks-([a-z]+)-').firstMatch(u)?.group(1)] ??
          pv.covers['harbor']!,
    );
  });
  test('playlists, privacy, rules and persistence per account', () async {
    final store = MemoryJsonStore();
    final col = Collection(store);
    final tracks = [
      for (final id in [1, 2, 3]) Track.fromJson(pv.trackJson(id)),
    ];
    await col.open(7);
    final s = col.create('Night', folder: 'Drive', tracks: tracks);
    expect(col.add(s, tracks), 0);
    col.listen(tracks.first, at: 0);
    col.listen(tracks.first, at: 0);
    col.listen(tracks.last);
    col.search('hello');
    col.recording = false;
    col.listen(tracks[1]);
    col.search('private');
    s.pinned = true;
    col.save();
    await col.saved;
    expect(store.data.values.single, isNot(contains('authorization')));
    expect(store.data.values.single, isNot(contains('transcodings')));
    await col.open(8);
    expect(col.shelves, isEmpty);
    expect(col.history, isEmpty);
    await col.open(7);
    expect(col.recording, isFalse);
    expect(col.queries, ['hello']);
    expect(col.shelves.single.folder, 'Drive');
    expect(col.shelves.single.pinned, isTrue);
    expect(col.folders, contains('Drive'));
    expect(col.resolve(col.shelves.single, []).map((t) => t.id), [1, 2, 3]);
    for (final pair in [
      (Rule.repeat, 1),
      (Rule.unheard, 2),
      (Rule.forgotten, 1),
    ]) {
      expect(
        col.resolve(Shelf(11, 'test', rule: pair.$1), tracks).single.id,
        pair.$2,
      );
    }
    col.clearHistory();
    expect(col.history, isEmpty);
    expect(col.queries, isEmpty);
    expect(col.resolve(col.shelves.single, []), hasLength(3));
    col.create('Smart', rule: Rule.recent);
    await col.saved;
    final copy = Collection(store);
    await copy.open(7);
    expect(copy.shelves.last.rule, Rule.recent);
    expect(
      copy.resolve(copy.shelves.last, tracks, likes: [tracks.last]).single.id,
      3,
    );
  });
  testWidgets('active tab alone uses an icon, including after Back', (
    tester,
  ) async {
    final h = await pv.boot(tester, ThemeMode.light);
    await tester.runAsync(() => h.playHarbor());
    await pv.settle(tester);
    await tester.tap(find.byType(AvatarButton));
    await pv.settle(tester);
    await pv.shoot(tester, h, 'account', prefix: 'ui_');
    await tester.tapAt(const Offset(10, 200));
    await pv.settle(tester);
    final tabs = find.byType(NavTabs);
    Finder inside(Finder f) => find.descendant(of: tabs, matching: f);
    for (final (name, icon) in [
      ('Likes', Icons.favorite_rounded),
      ('Home', Icons.home_rounded),
      ('Playlists', Icons.library_music_rounded),
      ('Queue', Icons.queue_music_rounded),
    ]) {
      if (name != 'Likes') {
        await tester.tap(inside(find.text(name)));
        await pv.settle(tester);
      }
      expect(inside(find.byIcon(icon)), findsOneWidget);
      expect(inside(find.text(name)), findsNothing);
      expect(inside(find.byType(Text)), findsNWidgets(3));
    }
    h.services.nav.back();
    await pv.settle(tester);
    expect(inside(find.byIcon(Icons.library_music_rounded)), findsOneWidget);
  });
  testWidgets('Home, listening history, smart mixes and local playlists', (
    tester,
  ) async {
    final h = await pv.boot(tester, ThemeMode.dark);
    final a = h.services;
    final col = a.library.collection;
    await tester.runAsync(() => h.playHarbor());
    await pv.settle(tester);
    expect(col.recent.first.id, 1);
    final shelf = col.create(
      'After hours',
      tracks: a.library.likes,
      folder: 'Evening',
    );
    shelf.pinned = true;
    col.save();
    a.studio.set('language', 2);
    await pv.settle(tester);
    await tester.tap(find.text('Главная'));
    await pv.settle(tester);
    expect(find.text('Главная'), findsOneWidget);
    await tester.tap(
      find.byType(TrackMenuRow).first,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await pv.settle(tester);
    expect(find.text('Добавить в плейлист'), findsOneWidget);
    await tester.tapAt(const Offset(12, 12));
    await pv.settle(tester);
    await pv.shoot(tester, h, 'home', prefix: 'v190_');
    await tester.tap(find.text('История'));
    await pv.settle(tester);
    expect(find.text('Не записывать'), findsOneWidget);
    a.nav.back();
    await pv.settle(tester);
    await tester.tap(find.text('After hours'));
    await pv.settle(tester);
    await pv.shoot(tester, h, 'playlist', prefix: 'v190_');
    expect(find.byType(TrackRow), findsWidgets);
    if (!a.player.shuffle) a.player.toggleShuffle();
    await tester.tap(find.text('Слушать всё'));
    await pv.settle(tester);
    expect(a.player.shuffle, isFalse);
    expect(a.player.current?.id, shelf.ids.first);
    await tester.tap(find.byIcon(Icons.reorder));
    await pv.settle(tester);
    await tester.tap(find.byIcon(Icons.image_outlined).at(1));
    await tester.pump();
    await tester.tap(find.text('Сохранить'));
    await pv.settle(tester);
    expect(shelf.coverId, shelf.ids[1]);
    await tester.tap(find.byIcon(Icons.checklist_rounded));
    await tester.pump();
    await tester.tap(find.byType(TrackRow).first);
    await tester.pump();
    await tester.tap(find.byIcon(Icons.remove_circle_outline));
    await pv.settle(tester);
    expect(shelf.ids.length, a.library.likes.length - 1);
    await tester.tap(find.text('Отменить'));
    await pv.settle(tester);
    expect(shelf.ids.length, a.library.likes.length);
    a.nav.go(const BrowseRoute(Destination.mixes));
    await pv.settle(tester);
    await tester.tap(find.text('На повторе'));
    await pv.settle(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Repeats');
    await tester.tap(find.text('Сохранить'));
    await pv.settle(tester);
    expect(col.shelves.last.rule, Rule.repeat);
  });
  testWidgets('global search and artist tracks in a compact window', (
    tester,
  ) async {
    final h = await pv.boot(
      tester,
      ThemeMode.light,
      size: const Size(800, 600),
    );
    final a = h.services;
    a.uiScale.set(UiScale.large);
    await pv.settle(tester);
    await tester.enterText(
      find.descendant(
        of: find.byType(SearchField),
        matching: find.byType(TextField),
      ),
      'low',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await pv.settle(tester);
    final col = a.library.collection;
    expect(col.queries, ['low']);
    col.clearHistory();
    expect(find.text('Artists'), findsOneWidget);
    await tester.tap(find.text('Artists'));
    await pv.settle(tester);
    expect(col.queries, isEmpty);
    await tester.tap(find.text('Low Antenna'));
    await pv.settle(tester);
    expect(find.byType(TrackRow), findsNWidgets(2));
    await pv.shoot(tester, h, 'artist', prefix: 'v190_');
    expect(a.nav.back(), isTrue);
    await pv.settle(tester);
    expect((a.nav.route as BrowseRoute).category, 'users');
    expect(find.text('Low Antenna'), findsOneWidget);
    expect(col.queries, isEmpty);
    a.nav.go(const BrowseRoute(Destination.home));
    await pv.settle(tester);
    await pv.shoot(tester, h, 'compact', prefix: 'v190_');
  });
}
