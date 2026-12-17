import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scglow/ui/widgets/track_row.dart';
import 'package:scglow/ui/widgets/page_parts.dart';
import 'package:scglow/ui/widgets/icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scglow/app/profile.dart';
import 'package:scglow/app/studio.dart';
import 'package:scglow/app/ui_state.dart';
import 'package:scglow/ui/settings.dart';
import 'package:scglow/ui/widgets/art_image.dart';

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
    ArtCache.override = (url) => MemoryImage(
      pv.covers[RegExp(r'artworks-([a-z]+)-').firstMatch(url)?.group(1)] ??
          pv.covers['harbor']!,
    );
  });
  test(
    'background reset restores theme and tint, including after import',
    () async {
      final h = pv.Harness();
      await h.setUp(ThemeMode.system);
      final a = h.services;
      Profile.background(a, 0xffffff);
      Profile.background(a, 0x131313);
      Profile.theme(a, ThemeMode.dark);
      expect(a.studio['background'], 0x131313);
      expect(a.tint.value, isFalse);
      final saved = Profile.capture(a);
      Profile.reset(a);
      Profile.apply(a, saved);
      Profile.background(a, -1);
      expect(a.theme.value, ThemeMode.system);
      expect(a.tint.value, isTrue);
      final legacy = Map.of(a.studio.values)
        ..remove('previousTint')
        ..remove('previousTheme');
      expect(Studio.decode(legacy), Studio.defaults);
    },
  );
  testWidgets('literal titles and keyboard access to an unliked heart', (
    tester,
  ) async {
    var likes = 0;
    final h = await pv.boot(
      tester,
      ThemeMode.dark,
      home: Material(
        child: Column(
          children: [
            const PageHeader(title: 'Night', literalTitle: true),
            HeartButton(
              liked: false,
              revealOnFocus: true,
              onTap: () => likes++,
            ),
          ],
        ),
      ),
    );
    h.services.studio.set('language', 2);
    await pv.settle(tester);
    expect(find.text('Night'), findsOneWidget);
    expect(find.byType(AgIcon), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(find.byType(AgIcon), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(likes, 1);
  });
  test('history restores the search, section and track', () async {
    final h = pv.Harness();
    await h.setUp(ThemeMode.dark);
    final app = h.services;
    final nav = app.nav;
    nav.go(const PlaylistsRoute());
    nav.query.value = 'harbor';
    nav.go(TrackRoute(app.library.likes.first));
    expect(nav.query.value, isEmpty);
    nav.go(const QueueRoute());
    nav.back();
    expect(nav.section, Section.playlists);
    nav.back();
    expect(nav.query.value, 'harbor');
    nav.forward();
    expect(nav.route, isA<TrackRoute>());
    nav.go(const LikesRoute());
    expect(nav.forward(), isFalse);
  });
  test('portable profile round trip, persistence and rejection without partial writes', () async {
    final h = pv.Harness();
    await h.setUp(ThemeMode.dark);
    final app = h.services;
    Profile.preset(app, 'Aurora');
    app.studio.set('language', 2);
    expect(Studio(app.prefs).locale, const Locale('ru'));
    final raw = Profile.encode(app);
    expect(raw, isNot(contains('token')));
    Profile.reset(app);
    Profile.apply(app, jsonDecode(raw));
    expect(Profile.encode(app), raw);
    expect(
      () => Profile.apply(app, {
        'version': 1,
        ...Profile.capture(app),
        'theme': 'light',
        'studio': {...Studio.defaults, 'blur': -1},
      }),
      throwsFormatException,
    );
    expect(Profile.encode(app), raw);
  });
  testWidgets('settings live preview, localization, search and undo', (
    tester,
  ) async {
    final h = await pv.boot(tester, ThemeMode.dark);
    final a = h.services;
    await tester.tap(find.byType(SettingsButton));
    await pv.settle(tester);
    await tester.tap(find.text('Русский'));
    await pv.settle(tester);
    expect(find.text('Настройки'), findsOneWidget);
    await tester.tap(find.text('Midnight'));
    await pv.settle(tester);
    expect(a.studio['accent'], 0x8ea8ff);
    await pv.shoot(tester, h, 'studio', prefix: 'v180_');
    await tester.ensureVisible(find.text('#8EA8FF'));
    await tester.tap(find.text('#8EA8FF'));
    await pv.settle(tester);
    await tester.enterText(find.byType(TextFormField), '#45AA91');
    await tester.pump();
    await tester.tap(find.text('Применить'));
    await pv.settle(tester);
    expect(a.studio['accent'], 0x45aa91);
    await tester.tap(find.text('Профили'));
    await pv.settle(tester);
    await tester.tap(find.text('Запомнить настройки'));
    await pv.settle(tester);
    a.studio.set('accent', 0);
    await tester.pump();
    await tester.tap(find.text('Применить сохранённые'));
    await pv.settle(tester);
    expect(a.studio['accent'], 0x45aa91);
    await tester.enterText(
      find.descendant(
        of: find.byType(SettingsCenter),
        matching: find.byType(TextField),
      ),
      'размытие',
    );
    await pv.settle(tester);
    expect(find.text('Размытие меню'), findsOneWidget);
    final slider = find.byType(Slider);
    final drag = await tester.startGesture(tester.getCenter(slider));
    await drag.moveBy(const Offset(60, 0));
    await tester.pump();
    expect(a.studio['blur'], 24);
    await drag.up();
    await tester.pump();
    expect(a.studio['blur'], greaterThan(24));
    await tester.tap(find.text('Отменить изменения'));
    await pv.settle(tester);
    expect(a.studio['accent'], -1);
    await tester.tap(find.text('Done'));
    await pv.settle(tester);
    expect(find.byType(SettingsCenter), findsNothing);
  });
  testWidgets('narrow window, large scale, Russian labels', (tester) async {
    final h = await pv.boot(
      tester,
      ThemeMode.light,
      size: const Size(800, 600),
    );
    final a = h.services;
    a.uiScale.set(UiScale.large);
    a.studio.set('language', 2);
    await pv.settle(tester);
    await tester.tap(find.byType(SettingsButton));
    await pv.settle(tester);
    for (final icon in [
      Icons.layers_outlined,
      Icons.graphic_eq_rounded,
      Icons.accessibility_new_rounded,
      Icons.tune_rounded,
    ]) {
      await tester.tap(find.byIcon(icon).first);
      await pv.settle(tester);
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.text('Готово'));
    await pv.settle(tester);
    await tester.tap(find.text('Плейлисты'));
    await pv.settle(tester);
    await tester.tap(find.text('Очередь'));
    await pv.settle(tester);
  });
}
