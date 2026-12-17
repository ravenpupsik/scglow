import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scglow/app/session_controller.dart';
import 'package:scglow/app/ui_state.dart';
import 'package:scglow/core/models.dart';
import 'package:scglow/ui/cover_scene.dart';
import 'package:scglow/ui/player_dock.dart';
import 'package:scglow/ui/screens/track_screen.dart';
import 'package:scglow/ui/theme/tokens.dart';
import 'package:scglow/ui/top_bar.dart';
import 'package:scglow/ui/track_panel.dart';
import 'package:scglow/ui/widgets/art_image.dart';
import 'package:scglow/ui/widgets/buttons.dart';
import 'package:scglow/ui/widgets/glass.dart';
import 'package:scglow/ui/widgets/icons.dart';
import 'package:scglow/ui/widgets/interactive.dart';
import 'package:scglow/ui/widgets/track_menu.dart';
import 'package:scglow/ui/widgets/track_row.dart';

import 'previews/preview_test.dart' as pv;
import 'support/finders.dart';

Matrix4 smokeTransform(WidgetTester tester) => tester
    .widget<Transform>(find.descendant(
        of: find.byType(SmokeBackground), matching: find.byType(Transform)))
    .transform;

void main() {
  setUpAll(() async {
    for (final f in Directory('test/previews/covers').listSync().whereType<File>()) {
      pv.covers[f.uri.pathSegments.last.split('.').first] = f.readAsBytesSync();
    }
    ArtCache.override = (url) => MemoryImage(pv.covers['harbor']!);
  });

  testWidgets('floating capsule: 82 dp, 1140 at 1280, centred, 16 dp up',
      (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark);
    await tester.runAsync(() => h.playHarbor());
    await pv.settle(tester);
    expect(find.byType(BackdropFilter), findsNothing);
    final r = tester.getRect(find.byType(FloatingPlayer));
    expect(r.size, const Size(1140, 82));
    expect(r.center.dx, closeTo(640, 0.01));
    expect(800 - r.bottom, closeTo(Dp.playerBottom, 0.01));
    expect(find.byType(PlayDrop), findsOneWidget);
    expect(find.text('Log out…'), findsNothing);
    expect(find.text('Likes'), findsWidgets);
    expect(find.text('Playlists'), findsOneWidget);
    expect(find.text('Queue'), findsOneWidget);
  });

  test('capsule keeps the reference width unless space is limited', () {
    expect(PlayerGeo.width(592), 560);
    expect(PlayerGeo.width(700), 668);
    expect(PlayerGeo.width(960), 928);
    expect(PlayerGeo.width(1280), 1140);
    expect(PlayerGeo.width(1920), 1140);
  });

  testWidgets('track menu follows the clicked row and copies its link by keyboard',
      (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark);
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    Finder row(String title) => find.ancestor(
      of: find.text(title),
      matching: find.byType(TrackMenuRow),
    );
    double opacity(String title) => tester.widget<AnimatedOpacity>(
      find.descendant(of: row(title), matching: find.byType(AnimatedOpacity)).first,
    ).opacity;
    Future<void> open(String title) async {
      final bounds = tester.getRect(row(title));
      await tester.tapAt(Offset(bounds.right - 12, bounds.center.dy),
        kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
      await pv.settle(tester);
    }

    await open('Glass Harbor');
    final surface = find.descendant(
      of: find.byType(FrostedGlass),
      matching: find.byWidgetPredicate((widget) => widget is Container &&
          widget.decoration is BoxDecoration &&
          (widget.decoration! as BoxDecoration).color == AgColors.night.cardGlass),
    );
    expect(surface, findsOneWidget);
    expect(find.text('Open in SoundCloud'), findsOneWidget);
    expect(find.text('Copy link'), findsOneWidget);
    expect(opacity('Glass Harbor'), 1);
    expect(opacity('Second Breakfast Protocol'), lessThan(1));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await pv.settle(tester);
    expect(find.text('Copy link'), findsNothing);
    expect(opacity('Second Breakfast Protocol'), 1);

    await open('Glass Harbor');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await pv.settle(tester);
    expect(copied, 'https://soundcloud.com/mira-solen/glass-harbor');
    expect(find.text('Link copied'), findsOneWidget);
    expect(opacity('Second Breakfast Protocol'), 1);
    h.services.messages.dismiss();

    await open('Second Breakfast Protocol');
    expect(find.text('Open track page'), findsOneWidget);
    expect(find.text('Copy link'), findsNothing);
    await tester.tapAt(const Offset(20, 700));
    await pv.settle(tester);
    expect(opacity('Glass Harbor'), 1);
  });

  testWidgets('compact dock wraps the title and credits before the controls', (tester) async {
    if (const bool.fromEnvironment('DOCK_PREVIEW')) {
      await tester.runAsync(pv.loadFonts);
    }
    final h = await pv.boot(tester, ThemeMode.dark);
    await tester.runAsync(() => h.playHarbor(atSec: 34, repeatOff: true));
    await pv.settle(tester);
    final player = h.services.player;
    const title = 'Мои клиенты (feat. Джон Гарик, ENTYPE & FEDUK)';
    const artists = 'BUSHIDO ZHO & WEX';
    await tester.runAsync(player.togglePlay);
    player.adopt(Track.fromJson({
      ...player.current!.toJson(),
      'title': title,
      'duration': 179000,
      'publisher_metadata': {'artist': artists},
    }));
    h.backend.emitDuration(const Duration(seconds: 179));
    await tester.pump();
    final dock = find.byType(FloatingPlayer);
    Finder inside(Finder f) => find.descendant(of: dock, matching: f);
    final heart = tester.getRect(inside(find.byType(HeartButton)));
    final seek = tester.getRect(inside(find.byType(SeekLine)));
    for (final text in [title, artists]) {
      final label = inside(find.text(text));
      final rect = tester.getRect(label);
      expect(tester.widget<Text>(label).maxLines, 2);
      expect(rect.right, lessThan(heart.left));
      expect(rect.right, lessThan(seek.left));
      expect(rect.bottom, lessThan(tester.getRect(dock).bottom));
    }
    if (const bool.fromEnvironment('DOCK_PREVIEW')) {
      expect(tester.getSize(inside(find.text(title))).height, greaterThan(30));
      expect(tester.getSize(inside(find.text(artists))).height, lessThan(20));
      await pv.shootRect(tester, h, 'compact_dock', tester.getRect(dock).inflate(14));
    }
    player.adopt(Track.fromJson({
      ...player.current!.toJson(),
      'publisher_metadata': {'artist': 'BUSHIDO ZHO, WEX, Джон Гарик, ENTYPE & FEDUK'},
    }));
    await tester.pump();
    expect(tester.getRect(inside(find.byType(ArtistName))).right, lessThan(heart.left));
    expect(tester.takeException(), isNull);
  });

  testWidgets('artist link is limited to the name in the capsule', (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark, size: const Size(1920, 1080));
    await tester.runAsync(() => h.playHarbor());
    await pv.settle(tester);
    final player = h.services.player;
    player.adopt(Track.fromJson({
      ...player.current!.toJson(),
      'publisher_metadata': {'artist': 'Mira'},
      'user': {'permalink_url': 'https://soundcloud.com/mira-solen'},
    }));
    await tester.pump();

    final artist = find.descendant(
      of: find.byType(FloatingPlayer),
      matching: find.text('Mira'),
    );
    final name = tester.getRect(artist);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: name.center);
    await tester.pump();
    expect(tester.widget<Text>(artist).style?.decoration, TextDecoration.underline);
    final blank = Offset(name.right + 12, name.center.dy);
    await mouse.moveTo(blank);
    await tester.pump();
    expect(tester.widget<Text>(artist).style?.decoration, TextDecoration.none);
    await tester.tapAt(blank);
    expect(h.services.panel.isOpen, isTrue);
    await pv.settle(tester);
  });

  testWidgets('seek row sits inside the capsule; times never overflow',
      (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark, size: const Size(960, 600));
    await tester.runAsync(() => h.playHarbor());
    await pv.settle(tester);
    final player = tester.getRect(find.byType(FloatingPlayer));
    final seek = tester.getRect(find.byType(SeekLine));
    expect(seek.center.dy - player.top, closeTo(PlayerGeo.seekY, 0.01));
    expect(seek.height, greaterThanOrEqualTo(12));
    for (final t in ['1:24', '3:42']) {
      final r = tester.getRect(find.descendant(
          of: find.byType(FloatingPlayer), matching: find.text(t)));
      expect(player.inflate(0.01).contains(r.topLeft), isTrue);
      expect(player.inflate(0.01).contains(r.bottomRight), isTrue);
    }
    expect(tester.getCenter(find.descendant(
            of: find.byType(FloatingPlayer), matching: find.text('1:24'))).dx,
        lessThan(seek.left));
    expect(tester.getCenter(find.descendant(
            of: find.byType(FloatingPlayer), matching: find.text('3:42'))).dx,
        greaterThan(seek.right));
  });

  testWidgets('list column: 24 dp margins at 960, 1140 dp max', (tester) async {
    await pv.boot(tester, ThemeMode.dark, size: const Size(960, 600));
    final card = tester.getRect(find.byType(GroupCard).first);
    expect(card.left, closeTo(24, 0.5));
    expect(card.right, closeTo(936, 0.5));
    await pv.boot(tester, ThemeMode.dark, size: const Size(1600, 900));
    expect(tester.getRect(find.byType(GroupCard).first).width, closeTo(1140, 0.5));
  });

  testWidgets('Likes uses aligned rows and library search with a clear button', (tester) async {
    final h = await pv.boot(tester, ThemeMode.light, size: const Size(1600, 900));
    final search = find.byType(SearchField);
    expect(tester.getSize(search), const Size(Dp.searchW, Dp.searchH));
    final cardSurface = find.descendant(
      of: find.byType(GroupCard),
      matching: find.byWidgetPredicate(
        (widget) => widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration! as BoxDecoration).color == AgColors.light.listGlass,
      ),
    );
    expect(cardSurface, findsOneWidget);
    final row = find.byType(TrackRow).first;
    expect(tester.getSize(row).height, Dp.libraryRow);
    final cover = find.descendant(of: row, matching: find.byType(ArtImage));
    expect(tester.getSize(cover).width, Dp.libraryCover);
    expect(find.byType(JumpToCurrent), findsNothing);
    await tester.enterText(find.byType(TextField), 'glass harbor');
    await tester.pump();
    expect(find.text('Search results'), findsOneWidget);
    expect(find.byType(TrackRow), findsOneWidget);
    await tester.tap(byLabel('Clear search'));
    await tester.pump();
    expect(h.services.nav.query.value, isEmpty);
    expect(find.text('Search results'), findsNothing);
  });

  testWidgets('Likes shows Jump to current only when it is outside the list viewport', (tester) async {
    pv.bigLibrary = true;
    addTearDown(() => pv.bigLibrary = false);
    final h = await pv.boot(tester, ThemeMode.dark, size: const Size(1280, 720));
    await tester.runAsync(() => h.playHarbor());
    await pv.settle(tester);
    final list = find.descendant(of: find.byType(GroupCard).first, matching: find.byType(ListView));
    expect(find.byType(JumpToCurrent), findsNothing);
    await tester.drag(list, const Offset(0, -500));
    await pv.settle(tester);
    expect(find.byType(JumpToCurrent), findsOneWidget);
    expect(tester.getBottomLeft(list).dy, lessThan(tester.getTopLeft(find.byType(JumpToCurrent)).dy));
    await tester.tap(find.byType(JumpToCurrent));
    await pv.settle(tester);
    expect(find.byType(JumpToCurrent), findsNothing);
  });

  testWidgets('missing artwork shows the note tile', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(AgColors.night),
      home: const Center(child: ArtImage(url: null, size: 32)),
    ));
    expect(find.byType(ArtPlaceholder), findsOneWidget);
    expect(isDefaultArt('https://a1.sndcdn.com/images/default_avatar_large.png'),
        isTrue);
  });

  testWidgets('refresh has a tooltip; Play all is primary', (tester) async {
    await pv.boot(tester, ThemeMode.dark);
    expect(byLabel('Refresh'), findsOneWidget);
    expect(find.byType(PlayAllChip), findsOneWidget);
  });

  testWidgets('capsule click toggles the panel; × and Esc close it',
      (tester) async {
    final h = await pv.boot(tester, ThemeMode.light, size: const Size(1920, 1080));
    await tester.runAsync(() => h.playHarbor());
    await pv.settle(tester);
    final player = find.byType(FloatingPlayer);
    await tester.tap(find.descendant(of: player, matching: find.text('Mira Solen')));
    await pv.settle(tester);
    expect(h.services.panel.isOpen, isTrue);
    expect(find.byType(TrackPanelView), findsOneWidget);
    expect(find.byType(TrackScreen), findsNothing);
    await tester.tap(find.descendant(of: player, matching: find.text('Mira Solen')));
    await pv.settle(tester);
    expect(h.services.panel.isOpen, isFalse);
    expect(find.byType(TrackPanelView), findsNothing);
    expect(player, findsOneWidget);
    h.services.panel.show();
    await pv.settle(tester);
    await tester.tap(byLabel('Close'));
    await pv.settle(tester);
    expect(h.services.panel.isOpen, isFalse);
    expect(find.byType(TrackPanelView), findsNothing);
    h.services.panel.show();
    await pv.settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await pv.settle(tester);
    expect(h.services.panel.isOpen, isFalse);
  });

  testWidgets('wide panel: list 55 % at x 40, panel beside it, above capsule',
      (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark, size: const Size(1920, 1080));
    await tester.runAsync(() => h.playHarbor());
    await pv.settle(tester);
    final closed = tester.getRect(find.byType(GroupCard).first);
    expect(closed.width, closeTo(1140, 0.5));
    expect(closed.center.dx, closeTo(960, 0.5));
    h.services.panel.show();
    await pv.settle(tester);
    final card = tester.getRect(find.byType(GroupCard).first);
    expect(card.left, closeTo(40, 0.5));
    expect(card.width, closeTo(1056, 0.5));
    final panel = tester.getRect(find.byType(TrackPanelView));
    const playerY = 1080 - 16 - Dp.playerH;
    expect(panel.left, closeTo(1124, 0.5));
    expect(panel.width, closeTo(756, 0.5));
    expect(panel.top, closeTo(60, 0.5));
    expect(panel.bottom, closeTo(playerY - 16, 0.5));
    expect(card.bottom, lessThanOrEqualTo(playerY - 20 + 0.5));
    final capsule = tester.getRect(find.byType(FloatingPlayer));
    expect(capsule.size, const Size(1140, Dp.playerH));
    expect(capsule.top, closeTo(playerY, 0.01));
    for (final t in ['Queue', 'Related', 'Comments', 'Now playing', 'Next up']) {
      expect(find.descendant(of: find.byType(TrackPanelView), matching: find.text(t)),
          findsOneWidget);
    }
    expect(find.text('Liked'), findsOneWidget);
    expect(find.byType(JumpToCurrent), findsNothing);
  });

  testWidgets('narrow overlay: 420 dp panel, scrim closes, list stays',
      (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark, size: const Size(1280, 800));
    await tester.runAsync(() => h.playHarbor());
    await pv.settle(tester);
    final before = tester.getRect(find.byType(GroupCard).first);
    h.services.panel.show();
    await pv.settle(tester);
    final after = tester.getRect(find.byType(GroupCard).first);
    expect(after, before);
    final panel = tester.getRect(find.byType(TrackPanelView));
    expect(panel.left, closeTo(844, 0.5));
    expect(panel.width, closeTo(420, 0.5));
    await tester.tapAt(const Offset(300, 300));
    await pv.settle(tester);
    expect(h.services.panel.isOpen, isFalse);
  });

  testWidgets('shuffle / repeat: dot when on, «1» for repeat one, no red',
      (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark);
    await tester.runAsync(() => h.playHarbor(shuffle: true, repeatOne: true));
    await pv.settle(tester);
    final toggles = tester.widgetList<ModeToggle>(find.byType(ModeToggle)).toList();
    expect(toggles.map((t) => t.on), [true, true]);
    expect(toggles.last.one, isTrue);
    expect(find.descendant(of: find.byType(ModeToggle).last, matching: find.text('1')),
        findsOneWidget);
    expect(byLabel('Shuffle on'), findsOneWidget);
    expect(byLabel('Repeat one'), findsOneWidget);
  });

  testWidgets('buttons have no hover tooltips anywhere', (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark, size: const Size(1920, 1080));
    await tester.runAsync(() => h.playHarbor());
    h.services.panel.show();
    await pv.settle(tester);
    expect(find.byType(Tooltip), findsNothing);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    final buttons = find.byWidgetPredicate(
        (w) => w is Interactive && w.semanticLabel != null);
    final labels = tester
        .widgetList<Interactive>(buttons)
        .map((w) => w.semanticLabel!)
        .toSet();
    expect(labels, containsAll(['Shuffle off', 'Previous', 'Next', 'Mute',
        'Account', 'Minimize', 'Close to tray', 'Close', 'Focus mode']));
    for (final l in labels) {
      await mouse.moveTo(tester.getCenter(byLabel(l).first));
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(Tooltip), findsNothing, reason: l);
    }
    await mouse.moveTo(Offset.zero);
    await pv.settle(tester);
  });

  testWidgets('comment marks sit below the bar and show a timed excerpt',
      (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark, size: const Size(1920, 1080));
    await tester.runAsync(() => h.playHarbor(atSec: 40));
    await pv.settle(tester);
    final seek = tester.getRect(find.byType(SeekLine));
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    final markX = seek.left + seek.width * 84 / 222;
    await gesture.moveTo(Offset(markX, seek.center.dy));
    await tester.pump();
    expect(find.byType(CountTip), findsNothing);
    await gesture.moveTo(Offset(markX, seek.center.dy + 5));
    await tester.pump();
    expect(find.text('1:24  ·  1 comment'), findsOneWidget);
    expect(find.text('The horn sits in the left channel.'), findsOneWidget);
    final tip = tester.getRect(find.byType(CountTip));
    expect(tip.bottom, lessThan(tester.getRect(find.byType(FloatingPlayer)).top));
    await gesture.moveTo(Offset(seek.left + seek.width * 13 / 222, seek.center.dy + 5));
    await tester.pump();
    expect(find.text('0:11  ·  3 comments'), findsOneWidget);
    await gesture.removePointer();
  });

  testWidgets('tabs switch sections', (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark);
    await tester.tap(find.text('Queue'));
    await pv.settle(tester);
    expect(h.services.nav.section, Section.queue);
    await tester.tap(find.text('Playlists'));
    await pv.settle(tester);
    expect(h.services.nav.section, Section.playlists);
  });

  Future<void> settingsPage(WidgetTester tester, String page) async {
    await tester.tap(byLabel('Account'));
    await pv.settle(tester);
    expect(find.text('UI scale'), findsNothing);
    expect(find.text('Transparent background'), findsNothing);
    await tester.tap(find.descendant(of: find.byType(AvatarMenu), matching: find.text('Settings')));
    await pv.settle(tester);
    await tester.tap(find.byTooltip(page));
    await pv.settle(tester);
  }

  Future<void> flip(WidgetTester tester, String label) async {
    final control = find.ancestor(of: find.text(label), matching: find.byType(Row)).first;
    final toggle = find.descendant(of: control, matching: find.byType(Switch));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await pv.settle(tester);
  }

  testWidgets('UI scale resizes the entire app and persists without restarting playback', (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark, size: const Size(1100, 720));
    await tester.runAsync(() => h.playHarbor());
    await pv.settle(tester);
    final player = h.services.player;
    final track = player.current;
    expect(h.services.uiScale.value, UiScale.medium);
    await settingsPage(tester, 'Accessibility');
    for (final scale in [UiScale.large, UiScale.small, UiScale.medium]) {
      await tester.tap(find.text(scale.label));
      await pv.settle(tester);
      expect(h.services.uiScale.value, scale);
      expect(UiScaleController(h.services.prefs).value, scale);
      final box = tester.renderObject<RenderBox>(find.byType(FloatingPlayer));
      final screenHeight = box.localToGlobal(Offset(0, box.size.height)).dy -
          box.localToGlobal(Offset.zero).dy;
      expect(screenHeight, closeTo(Dp.playerH * scale.factor, .01));
      expect(player.current, same(track));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('avatar menu sets the theme', (tester) async {
    final h = await pv.boot(tester, ThemeMode.light);
    await tester.tap(byLabel('Account'));
    await pv.settle(tester);
    expect(find.text('Check for updates'), findsOneWidget);
    expect(find.text('System'), findsOneWidget);
    await tester.tap(find.text('Night'));
    await pv.settle(tester);
    expect(h.services.theme.value, ThemeMode.dark);
    expect(h.services.prefs!.getString('theme_mode'), isNotNull);
  });

  testWidgets('window transparency follows the theme and the settings switch', (tester) async {
    final h = await pv.boot(tester, ThemeMode.light);
    double backgroundOpacity() => tester.widget<Opacity>(
      find.ancestor(of: find.byType(CoverBackground), matching: find.byType(Opacity)).first,
    ).opacity;
    expect(backgroundOpacity(), 0.94);
    h.services.theme.set(ThemeMode.dark);
    await tester.pump();
    expect(backgroundOpacity(), 0.95);
    await settingsPage(tester,'Glass & background');
    await flip(tester,'Transparent background');
    await tester.pump();
    expect(backgroundOpacity(), 1);
    expect(h.services.prefs!.getBool('translucent_window'), isFalse);
    await flip(tester,'Transparent background');
    await tester.pump();
    expect(backgroundOpacity(), 0.95);
  });

  testWidgets('tint from cover and pulse to beat: on by default, persisted',
      (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark);
    expect(h.services.tint.value, isTrue);
    expect(h.services.pulse.value, isTrue);
    await settingsPage(tester, 'Glass & background');
    await flip(tester, 'Tint from cover');
    await pv.settle(tester);
    expect(h.services.tint.value, isFalse);
    expect(h.services.prefs!.getBool('tint_from_cover'), isFalse);
    await tester.tap(find.byTooltip('Motion'));
    await pv.settle(tester);
    await flip(tester,'Pulse to beat');
    await pv.settle(tester);
    expect(h.services.pulse.value, isFalse);
    expect(h.services.prefs!.getBool('pulse_to_beat'), isFalse);
    expect(PulseController(h.services.prefs).value, isFalse);
  });

  testWidgets('logout Cancel keeps the session', (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark);
    await tester.tap(byLabel('Account'));
    await pv.settle(tester);
    await tester.tap(find.text('Log out…'));
    await pv.settle(tester);
    expect(find.text('Log out?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await pv.settle(tester);
    expect(find.text('Log out?'), findsNothing);
    expect(h.services.session.state, SessionState.ready);
  });

  testWidgets('sort chip persists the choice', (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark);
    await tester.tap(find.text('Date liked'));
    await pv.settle(tester);
    await tester.tap(find.text('Title'));
    await pv.settle(tester);
    expect(find.text('Title'), findsOneWidget);
    expect(h.services.prefs!.get('likes_sort'), isNotNull);
  });

  testWidgets('liked hearts rest grey, turn red on row hover', (tester) async {
    await pv.boot(tester, ThemeMode.dark);
    final c = AgColors.night;
    Color heartOf(String title) => tester
        .widget<AgIcon>(find.descendant(
            of: find.ancestor(of: find.text(title), matching: find.byType(TrackRow)),
            matching: find.byType(AgIcon)))
        .color;
    expect(heartOf('Copper Almanac'), c.heartRest);
    final g = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await g.addPointer(location: Offset.zero);
    await g.moveTo(tester.getCenter(find.text('Copper Almanac')));
    await tester.pump();
    expect(heartOf('Copper Almanac'), c.accent);
    await g.removePointer();
  });

  testWidgets('close button hides to the tray', (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark);
    h.services.window.active.value = true;
    await tester.tap(byLabel('Close to tray'));
    await tester.pump();
    expect(h.services.window.active.value, isFalse);
  });

  testWidgets('background drifts, but holds still with reduce motion',
      (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark);
    h.services.window.active.value = true;
    final a = smokeTransform(tester).clone();
    await pv.settle(tester);
    expect(smokeTransform(tester), isNot(equals(a)));
    h.services.window.active.value = false;

    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    h.services.window.active.value = true;
    final b = smokeTransform(tester).clone();
    await pv.settle(tester);
    expect(smokeTransform(tester), equals(b));
  });

  test('blob orbit: visible ellipse, 24 s, scale 0.96-1.06', () {
    expect(SmokeBackground.period, const Duration(seconds: 24));
    final poses = [for (var i = 0; i < 96; i++) SmokeBackground.pose(i / 96)];
    final xs = poses.map((p) => p.$1), ys = poses.map((p) => p.$2);
    final ss = poses.map((p) => p.$3);
    double span(Iterable<double> v) =>
        v.reduce((a, b) => a > b ? a : b) - v.reduce((a, b) => a < b ? a : b);
    expect(span(xs), closeTo(0.20, 0.005));
    expect(span(ys), closeTo(0.16, 0.005));
    expect(ss.reduce((a, b) => a < b ? a : b), closeTo(0.96, 0.001));
    expect(ss.reduce((a, b) => a > b ? a : b), closeTo(1.06, 0.001));
    final a = SmokeBackground.pose(0), b = SmokeBackground.pose(0.25);
    final c = SmokeBackground.pose(0.5);
    expect((a.$2 - c.$2).abs(), lessThan(1e-9));
    expect((b.$2 - a.$2).abs(), closeTo(0.08, 1e-9));
  });

  testWidgets('player transport is symmetric around the Play drop',
      (tester) async {
    final h = await pv.boot(tester, ThemeMode.dark);
    await tester.runAsync(() => h.playHarbor());
    await pv.settle(tester);
    double x(Finder f) => tester.getCenter(f).dx;
    Finder btn(Set<AgGlyph> g) => find.descendant(
        of: find.byType(FloatingPlayer),
        matching: find.byWidgetPredicate((w) =>
            (w is PlainIcon && g.contains(w.glyph)) ||
            (w is ModeToggle && g.contains(w.glyph))));
    final shuffle = x(btn({AgGlyph.shuffle}));
    final prev = x(btn({AgGlyph.prev}));
    final play = x(find.byType(PlayDrop));
    final next = x(btn({AgGlyph.next}));
    final repeat = x(btn({AgGlyph.repeat, AgGlyph.repeatOne}));
    expect(play, closeTo(tester.getCenter(find.byType(FloatingPlayer)).dx, .01));
    final volume = tester.getRect(find.byType(VolumeLine));
    final seek = tester.getRect(find.byType(SeekLine));
    expect(volume.center.dy, closeTo(tester.getCenter(find.byType(FloatingPlayer)).dy, .01));
    expect(volume.left, greaterThan(seek.right));
    expect(next - play, closeTo(play - prev, 0.01));
    expect(repeat - play, closeTo(play - shuffle, 0.01));
    expect(prev - shuffle, closeTo(repeat - next, 0.01));
    expect(prev - shuffle, lessThan(play - prev));
  });
}
