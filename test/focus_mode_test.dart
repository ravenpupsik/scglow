import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scglow/core/lyrics.dart';
import 'package:scglow/player/player_controller.dart';
import 'package:scglow/ui/cover_scene.dart';
import 'package:scglow/ui/focus_lyrics.dart';
import 'package:scglow/ui/focus_view.dart';
import 'package:scglow/ui/player_dock.dart';
import 'package:scglow/ui/top_bar.dart';
import 'package:scglow/ui/theme/tokens.dart';
import 'package:scglow/ui/track_panel.dart';
import 'package:scglow/ui/widgets/art_image.dart';
import 'package:scglow/ui/widgets/track_row.dart';

import 'lyrics_test.dart' show wordLyrics;
import 'previews/preview_test.dart' as pv;
import 'support/finders.dart';

Finder _washes() => find.byWidgetPredicate((w) => w is CustomPaint && w.painter is WashPainter);

final _cover = find.byKey(const ValueKey('capsule-cover'));
final _sharp = find.byKey(const ValueKey('focus-cover'));

double _opacityAbove(WidgetTester tester, Finder f) =>
    tester.widget<Opacity>(find.ancestor(of: f, matching: find.byType(Opacity)).first).opacity;

double _barOpacity(WidgetTester tester) {
  final op = find.ancestor(of: find.byType(FloatingPlayer), matching: find.byType(Opacity));
  if (op.evaluate().isEmpty) return 1;
  return tester.widget<Opacity>(op.first).opacity;
}

// The sharp art is the last child of the cover's stack, under an Opacity.
double _sharpOpacity(WidgetTester tester) {
  final stack = find.descendant(of: _sharp, matching: find.byType(Stack));
  if (stack.evaluate().isEmpty) return 0;
  final art = tester.widget<Stack>(stack.first).children.last;
  return art is Opacity ? art.opacity : 1;
}

Future<pv.Harness> _boot(WidgetTester tester, {Size size = const Size(1920, 1080)}) async {
  final h = await pv.boot(tester, ThemeMode.dark, size: size);
  await tester.runAsync(() => h.playHarbor(atSec: 40));
  await pv.settle(tester);
  return h;
}

Future<void> _enter(WidgetTester tester) async {
  await tester.tap(_cover);
  await tester.pump();
  await tester.pump(FocusGeo.enter);
  await tester.pump();
  await tester.pump();
}

String? _shownSharpUrl(WidgetTester tester) {
  final img = find.descendant(of: _sharp, matching: find.byType(Image));
  if (img.evaluate().isEmpty) return null;
  final key = tester.widget<Image>(img.last).key;
  return key is ValueKey<String> ? key.value.replaceFirst('focus-image|', '') : null;
}

void _expectRect(Rect got, Rect want, String reason) {
  expect(got.left, closeTo(want.left, 0.5), reason: reason);
  expect(got.top, closeTo(want.top, 0.5), reason: reason);
  expect(got.width, closeTo(want.width, 0.5), reason: reason);
  expect(got.height, closeTo(want.height, 0.5), reason: reason);
}

CoverScene _scene(WidgetTester tester) =>
    tester.widget<CoverSceneScope>(find.byType(CoverSceneScope)).scene;

// Waits until the sharp cover and its halo both show the current track.
Future<void> _waitInSync(WidgetTester tester, pv.Harness h) async {
  for (var i = 0; i < 80; i++) {
    final t = h.services.player.current!;
    if (_shownSharpUrl(tester) == artUrl(t.artworkUrl, ArtSize.t500) &&
        _scene(tester).art.value?.url == t.artworkUrl) {
      break;
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pump(FocusGeo.swap);
  await tester.pump();
}

void _expectInSync(WidgetTester tester, pv.Harness h, String step) {
  final t = h.services.player.current!;
  final bar = find.descendant(of: find.byType(FloatingPlayer), matching: find.text(t.title));
  expect(bar, findsOneWidget, reason: '$step: bar shows ${t.title}');
  expect(_shownSharpUrl(tester), artUrl(t.artworkUrl, ArtSize.t500), reason: '$step: sharp cover');
  expect(_scene(tester).art.value?.url, t.artworkUrl, reason: '$step: halo art');
  final halo = tester.widget<RawImage>(
    find
        .descendant(of: find.byKey(const ValueKey('focus-halo')), matching: find.byType(RawImage))
        .last,
  );
  expect(
    halo.image,
    same(_scene(tester).art.value!.glow),
    reason: '$step: halo is the current track\'s',
  );
  expect(h.services.focus.isOn, isTrue, reason: '$step: focus stays open');
}

void main() {
  setUpAll(() async {
    Directory(pv.out).createSync(recursive: true);
    for (final f in Directory('test/previews/covers').listSync().whereType<File>()) {
      pv.covers[f.uri.pathSegments.last.split('.').first] = f.readAsBytesSync();
    }
    ArtCache.override = (url) {
      final m = RegExp(r'artworks-([a-z]+)-').firstMatch(url);
      return MemoryImage(pv.covers[m?.group(1)] ?? pv.covers['harbor']!);
    };
    await pv.loadFonts();
  });

  testWidgets('cover click enters and leaves focus; Esc leaves it; there is no ✕', (tester) async {
    final h = await _boot(tester);
    expect(_sharpOpacity(tester), 0);
    await _enter(tester);
    expect(h.services.focus.isOn, isTrue);
    expect(_sharpOpacity(tester), 1);
    expect(find.byType(NavTabs), findsNothing, reason: 'chrome is offstage once Focus has settled');
    expect(find.byType(NavTabs, skipOffstage: false), findsOneWidget);
    expect(
      tester.widget<Offstage>(find.ancestor(of: find.byType(NavTabs, skipOffstage: false), matching: find.byType(Offstage)).first).offstage,
      isTrue,
    );
    expect(find.byKey(const ValueKey('focus-close')), findsNothing);
    expect(find.byKey(const ValueKey('focus-x')), findsNothing);

    final openSide = tester.getRect(_sharp).width;
    await tester.tap(_cover);
    await tester.pump();
    expect(h.services.focus.isOn, isTrue, reason: 'the capsule thumbnail never exits Focus');
    await tester.tap(_sharp);
    await tester.pump();
    expect(h.services.focus.isOn, isFalse);
    await tester.pump(const Duration(milliseconds: 100));
    final restSide = CoverBackground.coverRect(const Size(1920, 1080)).width;
    expect(
      tester.getRect(_sharp).width,
      inExclusiveRange(math.min(restSide, openSide), math.max(restSide, openSide)),
      reason: 'the exit moves the cover back to the resting blur',
    );
    await tester.pump(FocusGeo.exit);
    await tester.pump();
    expect(_sharpOpacity(tester), 0);
    expect(find.byType(NavTabs), findsOneWidget);
    expect(find.byType(NavTabs), findsOneWidget);
    expect(_opacityAbove(tester, find.byType(NavTabs)), 1);

    await _enter(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await pv.settle(tester);
    expect(h.services.focus.isOn, isFalse);
  });

  testWidgets('enter and leave 10 times in a row, mid-animation too', (tester) async {
    final h = await _boot(tester);
    final rest = tester.getRect(find.byType(FloatingPlayer));
    for (var i = 0; i < 10; i++) {
      await tester.tap(_cover);
      await tester.pump();
      await tester.pump(Duration(milliseconds: i.isEven ? 120 : 420));
      await tester.tap(_sharp);
      await tester.pump();
      await tester.pump(Duration(milliseconds: i.isEven ? 90 : 420));
    }
    await tester.pump(FocusGeo.glow);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(h.services.focus.isOn, isFalse);
    expect(_sharpOpacity(tester), 0);
    expect(tester.getRect(find.byType(FloatingPlayer)), rest);
    expect(find.byType(NavTabs), findsOneWidget);
    expect(_opacityAbove(tester, find.byType(NavTabs)), 1);
  });

  testWidgets(
    'panel open in focus: cover and bar centre in the free area; Esc closes the panel first',
    (tester) async {
      const size = Size(1920, 1080);
      final h = await _boot(tester);
      await _enter(tester);
      expect(tester.getRect(_sharp).center.dx, closeTo(size.width / 2, 0.5));
      expect(tester.getRect(find.byType(FloatingPlayer)).center.dx, closeTo(size.width / 2, 0.5));

      // Open the panel from the bar: Focus stays.
      final box = tester.getRect(find.byType(FloatingPlayer));
      await tester.tapAt(Offset(box.right - 6, box.top + 4));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 120));
      final mid = tester.getRect(_sharp).center.dx;
      expect(mid, lessThan(size.width / 2), reason: 'it glides, not jumps');
      await pv.settle(tester);
      expect(h.services.focus.isOn, isTrue);
      expect(h.services.panel.isOpen, isTrue);
      final lay = FocusLayout.of(size, panelT: 1);
      expect(lay.leftWidth, lessThan(size.width));
      final cover = tester.getRect(_sharp);
      final bar = tester.getRect(find.byType(FloatingPlayer));
      expect(cover.center.dx, closeTo(lay.cover.center.dx, 0.5));
      expect(bar.center.dx, closeTo(lay.capsule.center.dx, 0.5));
      expect(cover.right, lessThan(lay.panel.left), reason: 'clear of the panel');
      expect(bar.right, lessThan(lay.panel.left));
      final panel = tester.getRect(find.byType(TrackPanelView));
      expect(panel.left, closeTo(lay.panel.left, 0.5));
      expect(find.byType(TrackPanelView), findsOneWidget, reason: 'the panel stays in focus');

      // Esc: the panel first, Focus second.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await pv.settle(tester);
      expect(h.services.panel.isOpen, isFalse);
      expect(h.services.focus.isOn, isTrue, reason: 'one Esc is one step');
      expect(tester.getRect(_sharp).center.dx, closeTo(size.width / 2, 0.5));
      expect(tester.getRect(find.byType(FloatingPlayer)).center.dx, closeTo(size.width / 2, 0.5));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await pv.settle(tester);
      expect(h.services.focus.isOn, isFalse);
      expect(h.services.panel.isOpen, isFalse);
    },
  );

  testWidgets('entering and leaving Focus moves the capsule and panel header continuously', (
    tester,
  ) async {
    final h = await _boot(tester);
    h.services.panel.show();
    await pv.settle(tester);
    final panel = find.byType(TrackPanelView);
    final title = find.descendant(of: panel, matching: find.text('Glass Harbor')).first;
    final cover = find.descendant(of: panel, matching: find.byType(ArtImage)).first;
    double titleY() => tester.getTopLeft(title).dy;
    double barX() => tester.getCenter(find.byType(FloatingPlayer)).dx;
    final startY = titleY();
    final startX = barX();
    final queueY = tester.getTopLeft(find.text('Next up')).dy;
    h.services.focus.enter();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(titleY(), closeTo(startY, 1));
    expect(barX(), closeTo(startX, 1));
    await tester.pump(const Duration(milliseconds: 220));
    final middleY = titleY();
    final middleX = barX();
    final middleQueue = tester.getTopLeft(find.text('Next up')).dy;
    expect(_opacityAbove(tester, cover), inExclusiveRange(0, 1));
    await tester.pump(FocusGeo.enter);
    final focusY = titleY();
    expect(middleY, inExclusiveRange(focusY, startY));
    expect(middleX, inExclusiveRange(barX(), startX));
    expect(middleQueue, inExclusiveRange(tester.getTopLeft(find.text('Next up')).dy, queueY));
    h.services.focus.exit();
    await tester.pump();
    await tester.pump();
    await tester.pump(FocusGeo.exit ~/ 2);
    expect(titleY(), inExclusiveRange(focusY, startY));
    await tester.pump(FocusGeo.exit);
    expect(titleY(), closeTo(startY, 0.5));
    expect(barX(), closeTo(startX, 0.5));
  });

  testWidgets('Esc with the panel open and Focus on: panel, then Focus, in two presses', (
    tester,
  ) async {
    final h = await _boot(tester);
    h.services.panel.show();
    await pv.settle(tester);
    await _enter(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await pv.settle(tester);
    expect(h.services.panel.isOpen, isFalse);
    expect(h.services.focus.isOn, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await pv.settle(tester);
    expect(h.services.focus.isOn, isFalse);
  });

  testWidgets('empty capsule space in focus opens the panel and stays in focus', (tester) async {
    final h = await _boot(tester);
    await _enter(tester);
    final box = tester.getRect(find.byType(FloatingPlayer));
    await tester.tapAt(Offset(box.right - 6, box.top + 4));
    await pv.settle(tester);
    expect(h.services.focus.isOn, isTrue);
    expect(h.services.panel.isOpen, isTrue);
    expect(find.text('Next up'), findsOneWidget);
    expect(find.text('Now playing'), findsNothing);
    final moved = tester.getRect(find.byType(FloatingPlayer));
    await tester.tapAt(Offset(moved.right - 6, moved.top + 4));
    await pv.settle(tester);
    expect(h.services.panel.isOpen, isFalse);
    expect(h.services.focus.isOn, isTrue);
  });

  testWidgets('long lyrics build a small viewport and follow distant seeks both ways', (tester) async {
    const sample = [
      'Another train is leaving',
      'Against the morning sky',
      'A window full of colours',
      'And a streetlight passing by',
      'All the city lights are fading',
      'As we cross the river bend',
      'Take me where the music goes',
      'And let the night begin again',
    ];
    final repository = LyricsRepository(MockClient((request) async {
      final query = request.url.queryParameters;
      final lines = [for (var i=0;i<1000;i++)
        '[${(i~/60).toString().padLeft(2,'0')}:${(i%60).toString().padLeft(2,'0')}.00]${i<8?sample[i]:'Line $i'}'];
      return http.Response(jsonEncode({
        'trackName':query['track_name'], 'artistName':query['artist_name'],
        'duration':int.parse(query['duration']!), 'syncedLyrics':lines.join('\n'),
      }),200);
    }));
    final h=await pv.boot(tester,ThemeMode.dark,lyricsRepository:repository);
    await tester.runAsync(()=>h.playHarbor(atSec:3));
    await pv.settle(tester);
    await tester.tap(byLabel('Show lyrics'));
    await pv.settle(tester);
    await pv.shoot(tester,h,'lyrics',prefix:'ui_');
    final viewport=find.byType(FocusLyrics);
    expect(find.descendant(of:viewport,matching:find.byType(Text)).evaluate().length,lessThan(50));
    for(final seconds in [580,24]){
      h.services.player.position.value=Duration(seconds:seconds);
      await pv.settle(tester);
      expect(find.text('Line $seconds').hitTestable(),findsOneWidget);
    }
  });

  testWidgets('Focus lyrics highlight and seek, then follow plain and missing tracks', (tester) async {
    final repository = LyricsRepository(MockClient((request) async {
      final query = request.url.queryParameters;
      final title = query['track_name'];
      if (title != 'Glass Harbor' && title != 'Second Breakfast Protocol') {
        return http.Response('', 404);
      }
      return http.Response(jsonEncode({
        'trackName': title,
        'artistName': query['artist_name'],
        'duration': int.parse(query['duration']!),
        if (title == 'Glass Harbor') 'lyricsfile': wordLyrics,
        if (title == 'Second Breakfast Protocol') 'plainLyrics': 'Static lyrics',
      }), 200);
    }));
    final h = await pv.boot(tester, ThemeMode.dark,
        size: const Size(1920, 1080), lyricsRepository: repository);
    await tester.runAsync(() => h.playHarbor(atSec: 1));
    await pv.settle(tester);
    expect(h.services.focus.isOn, isFalse);
    expect(
      tester.getCenter(byLabel('Show lyrics')).dx,
      greaterThan(tester.getCenter(byLabel('Repeat all')).dx),
    );
    await tester.tap(byLabel('Show lyrics'));
    await tester.pump();
    await pv.settle(tester);
    expect(h.services.focus.isOn, isTrue);
    expect(find.byType(FocusLyrics), findsOneWidget);
    expect(find.text('Lyrics'), findsOneWidget);
    expect(find.text('Synced'), findsOneWidget);
    expect(byLabel('Close lyrics'), findsNothing);
    expect(tester.getCenter(_sharp).dx, lessThan(960));
    expect(find.byType(FocusSide), findsNothing);

    final line = find.byWidgetPredicate(
      (widget) => widget is Text && widget.textSpan?.toPlainText() == 'First second',
    );
    Color? wordColor(int i) {
      final span = tester.widget<Text>(line).textSpan! as TextSpan;
      return (span.children![i] as TextSpan).style!.color;
    }
    expect(wordColor(0), AgColors.night.ink);
    final viewport = tester.getRect(find.byType(FocusLyrics));
    expect(tester.getCenter(line).dy, lessThan(viewport.center.dy));
    h.services.player.position.value = const Duration(milliseconds: 2150);
    await tester.pump();
    expect(wordColor(1), AgColors.night.ink);
    final next = find.text('Next line');
    final startY = tester.getCenter(next).dy;
    final quiet = tester.widget<Text>(next).style!.color!;
    await tester.tap(next.hitTestable());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final midY = tester.getCenter(next).dy;
    final midColor = tester.widget<Text>(next).style!.color!;
    expect(midColor.a, greaterThan(quiet.a));
    expect(midColor.a, lessThan(AgColors.night.ink.a));
    expect(midY, lessThan(startY));
    await pv.settle(tester);
    expect(tester.getCenter(next).dy, lessThan(midY));
    expect(h.services.player.position.value, const Duration(seconds: 4));
    expect(tester.widget<Text>(next).style?.color, AgColors.night.ink);

    void play(int id) {
      final track = h.services.library.likes.firstWhere((track) => track.id == id);
      unawaited(h.services.player.playTracks([track]));
    }
    play(2);
    await pv.settle(tester);
    expect(find.text('Static lyrics'), findsOneWidget);
    expect(find.text('Plain text'), findsOneWidget);
    play(5);
    await pv.settle(tester);
    expect(find.byType(FocusLyrics), findsNothing);
    expect(byLabel('Show lyrics'), findsNothing);
    expect(byLabel('Lyrics unavailable'), findsOneWidget);
    expect(tester.getCenter(_sharp).dx, closeTo(960, 0.5));
    h.services.focus.exit();
    await pv.settle(tester);
    expect(byLabel('Lyrics unavailable'), findsOneWidget);
    await tester.tapAt(tester.getCenter(byLabel('Lyrics unavailable')));
    expect(h.services.focus.isOn, isFalse);
    expect(h.services.panel.isOpen, isFalse);
  });

  testWidgets('Focus hides the capsule after idle and pointer movement brings it back', (tester) async {
    await _boot(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(200, 300));
    await tester.pump();
    await _enter(tester);
    await tester.pump(const Duration(milliseconds: 16));
    final bar = find.byType(FloatingPlayer);
    final visibleY = tester.getTopLeft(bar).dy;
    expect(_barOpacity(tester), 1);
    await mouse.moveTo(const Offset(210, 310));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 3010));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(_barOpacity(tester), inExclusiveRange(0, 1));
    expect(tester.getTopLeft(bar).dy, greaterThan(visibleY));
    await tester.pump(const Duration(milliseconds: 150));
    expect(_barOpacity(tester), 0);
    expect(bar.hitTestable(), findsNothing);
    expect(find.byType(FocusSide), findsNothing);
    expect(tester.getCenter(_sharp).dy, closeTo(540, 0.5));
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      SystemMouseCursors.none,
    );
    await mouse.moveTo(const Offset(220, 320));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_barOpacity(tester), 1);
    expect(tester.getTopLeft(bar).dy, closeTo(visibleY, 0.5));
    expect(
      RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
      isNot(SystemMouseCursors.none),
    );
  });

  test('v6.1 geometry: 1920×1032 empty and with the queue panel', () {
    const size = Size(1920, 1032);
    final empty = FocusLayout.of(size, panelT: 0);
    expect(empty.side, closeTo(495.36, 0.01));
    expect(empty.capWidth, Dp.column);
    expect(empty.cover.center.dx, closeTo(960, 0.5));
    expect(empty.capsule.top - empty.cover.bottom, 56);
    expect(empty.cover.top, closeTo(size.height - empty.capsule.bottom, 0.5));
    final queue = FocusLayout.of(size, panelT: 1);
    expect(queue.panel.width, 756);
    expect(queue.panel.left, 1124);
    expect(queue.leftWidth, 1108);
    expect(queue.overlay, isFalse);
    expect(queue.cover.center.dx, closeTo(554, 0.5));
    expect(queue.capsule.center.dx, closeTo(554, 0.5));
    expect(FocusGeo.panelWidth(1400), 756);
    expect(FocusGeo.panelWidth(1399), 420);
    expect(FocusGeo.capsuleWidth(800), 768);
    expect(FocusGeo.capsuleWidth(700), 668);
    expect(FocusGeo.capsuleWidth(560), 560);
  });

  testWidgets('cover size, 56 dp gap, responsive player centred', (tester) async {
    expect(FocusGeo.side(const Size(1920, 1080)), closeTo(518.4, 0.01));
    expect(FocusGeo.side(const Size(2560, 1440)), 520);
    expect(FocusGeo.side(const Size(1280, 800)), 384);
    expect(FocusGeo.side(const Size(1000, 600)), 288);
    expect(FocusGeo.side(const Size(400, 900)), 384);
    for (final size in const [Size(1920, 1080), Size(1280, 800), Size(1000, 600)]) {
      await _boot(tester, size: size);
      await _enter(tester);
      final rect = tester.getRect(_sharp);
      final lay = FocusLayout.of(size, panelT: 0);
      expect(rect.width, closeTo(lay.side, 0.5), reason: '$size');
      expect(rect.center.dx, closeTo(size.width / 2, 0.5));
      final bar = tester.getRect(find.byType(FloatingPlayer));
      expect(bar.top - rect.bottom, closeTo(FocusGeo.gap, 0.5), reason: 'fixed 56 dp gap, $size');
      expect(
        rect.top,
        closeTo(size.height - bar.bottom - FocusGeo.focusStats, 0.5),
        reason: 'the group centres with the stats reserve under the bar, $size',
      );
      expect(bar.bottom, lessThanOrEqualTo(size.height - 24 + 0.5), reason: 'the bar always fits');
      expect(bar.width, closeTo(lay.capWidth, 0.01));
    }
  });

  testWidgets('Space and arrows work in focus, not inside the search field', (tester) async {
    final h = await _boot(tester);
    final p = h.services.player;
    await _enter(tester);
    final start = p.position.value;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(p.position.value - start, const Duration(seconds: 5));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(start - p.position.value, const Duration(seconds: 5));
    final playing = p.playing;
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await pv.settle(tester);
    expect(p.playing, !playing);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await pv.settle(tester);
    expect(p.playing, playing);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await pv.settle(tester);
    await tester.tap(find.byType(SearchField));
    await tester.pump();
    final before = p.position.value;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await pv.settle(tester);
    expect(p.position.value, before);
    expect(p.playing, playing);
  });

  testWidgets('double click on a track plays it and opens focus; one click only plays', (
    tester,
  ) async {
    final h = await _boot(tester);
    final row = find.ancestor(of: find.text('Copper Almanac'), matching: find.byType(TrackRow));
    await tester.tap(row);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump();
    expect(h.services.player.current?.title, 'Copper Almanac', reason: 'no wait for a 2nd click');
    await tester.pump(const Duration(milliseconds: 400));
    expect(h.services.focus.isOn, isFalse);

    final other = find.ancestor(
      of: find.text('Second Breakfast Protocol'),
      matching: find.byType(TrackRow),
    );
    await tester.tap(other);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(other);
    await tester.pump();
    expect(h.services.player.current?.title, 'Second Breakfast Protocol');
    expect(h.services.focus.isOn, isTrue);
  });

  testWidgets('focus: tinted wash + dither, no orbs, cover glow on nightWash', (tester) async {
    final h = await _boot(tester);
    await _enter(tester);
    await _waitInSync(tester, h);
    expect(_washes(), findsWidgets, reason: 'the Focus wash stays up');
    expect(find.byKey(const ValueKey('focus-backdrop')), findsNothing);
    expect(find.byKey(const ValueKey('backdrop-beat')), findsNothing);
    expect(find.byKey(const ValueKey('backdrop-spot-0')), findsNothing);
    final base = find.byKey(const ValueKey('focus-base'));
    expect(base, findsOneWidget);
    expect(tester.widget<ColoredBox>(base).color, AgColors.nightWash);
    expect(tester.getTopLeft(base), Offset.zero);
    expect(tester.getSize(base), const Size(1920, 1080));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('focus-halo')),
        matching: find.byType(RawImage),
      ),
      findsOneWidget,
    );

    await tester.tap(byLabel('Next'));
    await pv.settle(tester);
    await _waitInSync(tester, h);
    expect(tester.widget<ColoredBox>(base).color, AgColors.nightWash);
    expect(_washes(), findsWidgets);
    expect(find.byKey(const ValueKey('focus-backdrop')), findsNothing);
  });

  testWidgets('glow: 1.6× the cover, baked α 0.55, under the sharp cover', (tester) async {
    final h = await _boot(tester);
    await _enter(tester);
    await _waitInSync(tester, h);
    final side = tester.getRect(_sharp).width;
    final halo = find.descendant(
      of: find.byKey(const ValueKey('focus-halo')),
      matching: find.byType(RawImage),
    );
    expect(halo, findsOneWidget);
    final raw = tester.widget<RawImage>(halo);
    expect(raw.color, isNull, reason: 'alpha is in the pixels, not a modulate tint');
    expect(
      raw.image,
      same(_scene(tester).art.value!.glow),
      reason: 'built once with the track art',
    );
    expect(tester.getSize(halo).width / side, closeTo(FocusGeo.halo, 0.01));
    expect(tester.getRect(halo).center, tester.getRect(_sharp).center);
    final stack = find.ancestor(of: _sharp, matching: find.byType(Stack)).first;
    final kids = tester.widget<Stack>(stack).children;
    expect(kids.first.runtimeType.toString(), '_Halo');
  });

  testWidgets('cover switch: Next slides the stack left over 400 ms, Prev mirrors it', (tester) async {
    final h = await _boot(tester);
    await _enter(tester);
    await _waitInSync(tester, h);
    expect(FocusGeo.swap, const Duration(milliseconds: 400));
    expect(FocusGeo.swapCurve, Curves.easeOutCubic);
    final centre = tester.getRect(_sharp);
    final first = _shownSharpUrl(tester)!;
    Finder card(String url) => find.byKey(ValueKey('focus-image|$url')).first;
    Rect cardRect(String url) => tester.getRect(card(url));
    _expectRect(cardRect(first), centre, 'the current cover rests centred');

    final id = h.services.player.current!.id;
    await tester.tap(byLabel('Next'));
    // Step in small slices until the old cover has started to leave.
    var moving = false;
    for (var i = 0; i < 400 && !moving; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 16));
      moving = h.services.player.current!.id != id && cardRect(first).center.dx < centre.center.dx - 1;
    }
    expect(moving, isTrue, reason: 'the old cover slides left');
    final mid = cardRect(first);
    expect(mid.width, lessThan(centre.width), reason: 'and shrinks');
    expect(h.services.player.lastMove, TrackMove.forward);
    await tester.pump(FocusGeo.swap);
    await tester.pump();
    final want = _shownSharpUrl(tester)!;
    expect(want, isNot(first));
    _expectRect(cardRect(want), centre, 'the next cover ends centred');
    _expectRect(
      cardRect(first),
      FocusLayout.sideRect(centre, left: true),
      'the old cover rests as the previous one',
    );

    await tester.tap(byLabel('Previous'));
    await tester.pump();
    expect(h.services.player.lastMove, TrackMove.backward);
    await _waitInSync(tester, h);
    expect(_shownSharpUrl(tester), first);
    _expectRect(cardRect(first), centre, 'Prev brings it back');
  });

  testWidgets('regression: focus cover and halo follow every track change', (tester) async {
    final h = await _boot(tester);
    final p = h.services.player;
    await _enter(tester);
    await _waitInSync(tester, h);
    _expectInSync(tester, h, 'open');
    for (var i = 0; i < 3; i++) {
      await tester.tap(byLabel('Next'));
      await pv.settle(tester);
      await _waitInSync(tester, h);
      _expectInSync(tester, h, 'next ${i + 1}');
    }
    await tester.tap(byLabel('Previous'));
    await pv.settle(tester);
    await _waitInSync(tester, h);
    _expectInSync(tester, h, 'previous');
    final before = p.current!.id;
    final length = Duration(milliseconds: p.current!.durationMs);
    h.backend.emitDuration(length);
    h.backend.emitPosition(length - const Duration(seconds: 1));
    await pv.settle(tester);
    h.backend.finish();
    await pv.settle(tester);
    await _waitInSync(tester, h);
    expect(p.current!.id, isNot(before), reason: 'the track ended by itself');
    _expectInSync(tester, h, 'natural end');
    await tester.runAsync(() => p.playAt(p.queue.index + 2));
    await pv.settle(tester);
    await _waitInSync(tester, h);
    _expectInSync(tester, h, 'from the queue');
  });

  testWidgets('window caption buttons are alpha 0 and not hit-testable in Focus', (tester) async {
    final h = await _boot(tester);
    final buttons = find.byType(WindowButtons);
    expect(buttons, findsOneWidget);
    double opacity() => tester
        .widget<Opacity>(find.ancestor(of: buttons, matching: find.byType(Opacity)).first)
        .opacity;
    bool ignoring() => tester
        .widget<IgnorePointer>(find.ancestor(of: buttons, matching: find.byType(IgnorePointer)).first)
        .ignoring;
    expect(opacity(), 1);
    expect(ignoring(), isFalse);

    await _enter(tester);
    expect(h.services.focus.isOn, isTrue);
    expect(opacity(), 0);
    expect(ignoring(), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await pv.settle(tester);
    expect(h.services.focus.isOn, isFalse);
    expect(opacity(), 1);
    expect(ignoring(), isFalse);
  });
}
