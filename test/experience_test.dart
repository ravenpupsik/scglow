import 'dart:io';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scglow/app/collection.dart';
import 'package:scglow/app/studio.dart';
import 'package:scglow/core/json_store.dart';
import 'package:scglow/core/lyrics.dart';
import 'package:scglow/platform/desktop_lyrics.dart';
import 'package:scglow/ui/experience.dart';
import 'package:scglow/ui/settings.dart';
import 'package:scglow/ui/visualizer.dart';
import 'package:scglow/ui/widgets/art_image.dart';

import 'previews/preview_test.dart' as pv;
import 'support/fakes.dart';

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

void main() {
  setUpAll(() async {
    await pv.loadFonts();
    Directory(pv.out).createSync(recursive: true);
    final cover = MemoryImage(
      File('test/previews/covers/harbor.png').readAsBytesSync(),
    );
    ArtCache.override = (_) => cover;
  });

  test('old looks keep their values and gain safe Focus defaults', () {
    final old = Map.of(Studio.defaults)
      ..removeWhere((key, _) => Studio.glowDefaults.containsKey(key));
    old['accent'] = 123;
    expect(Studio.decode(old)['accent'], 123);
    expect(Studio.decode(old)['idle'], 3);
    expect(() => Studio.decode({...old, 'visual': 999}), throwsFormatException);
  });

  test(
    'moments persist separately, even with history disabled or cleared',
    () async {
      final col = Collection(MemoryJsonStore());
      await col.open(9);
      col.recording = false;
      expect(col.bookmark(track(3), const Duration(milliseconds: 450)), isTrue);
      expect(
        col.bookmark(track(3), const Duration(milliseconds: 600)),
        isFalse,
      );
      col.clearHistory();
      await col.open(0);
      expect(col.moments, isEmpty);
      expect(col.bookmark(track(3), Duration.zero), isFalse);
      expect(col.bookmark(track(-1), Duration.zero), isTrue);
      await col.open(9);
      expect(col.moments.single.ms, 450);
      expect(col.lookup(3), isNotNull);
      col.removeMoment(col.moments.single);
      expect(col.lookup(3), isNull);
      await col.open(0);
      expect(col.moments.single.id, -1);
    },
  );

  test('timed overlay handles gaps, backwards seeks and plain text', () {
    const lyrics = TrackLyrics([
      LyricLine('A', 500, endMs: 1300),
      LyricLine('B', 2000),
    ], '');
    expect(lyrics.timedLine(2200), 'B');
    expect(lyrics.timedLine(1400), isNull);
    expect(lyrics.timedLine(500), 'A');
    expect(lyrics.timedLine(499), isNull);
    expect(const TrackLyrics([], 'Plain').timedLine(500), isNull);
  });

  testWidgets('palette opens Studio, previews and saves a named look', (
    tester,
  ) async {
    final h = await pv.boot(tester, ThemeMode.dark);
    await shortcut(tester, LogicalKeyboardKey.keyK);
    expect(find.text('Command Palette'), findsOneWidget);
    await pv.shoot(tester, h, 'commands', prefix: 'v220_');
    final field = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, 'studio');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await pv.settle(tester);
    expect(find.byType(SettingsCenter), findsOneWidget);
    await tester.tap(find.text('Orbit'));
    await pv.settle(tester);
    expect(h.services.studio['visual'], 2);
    await pv.shoot(tester, h, 'studio', prefix: 'v220_');
    await tester.tap(find.text('Profiles'));
    await pv.settle(tester);
    await tester.tap(find.text('New profile'));
    await pv.settle(tester);
    await tester.enterText(find.byType(TextFormField), 'After hours');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await pv.settle(tester);
    h.services.studio.set('visual', 0);
    await tester.pump();
    await tester.tap(find.text('After hours'));
    await pv.settle(tester);
    expect(h.services.studio['visual'], 2);
    await tester.tap(find.byIcon(Icons.edit_outlined).first);
    await pv.settle(tester);
    await tester.enterText(find.byType(TextFormField), 'AFTER HOURS');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await pv.settle(tester);
    expect(find.text('AFTER HOURS'), findsOneWidget);
  });

  testWidgets(
    'shortcuts save and seek to an exact moment and toggle the overlay',
    (tester) async {
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        glowChannel,
        (call) async {
          calls.add(call);
          return null;
        },
      );
      final h = await pv.boot(tester, ThemeMode.dark);
      await tester.runAsync(() => h.playHarbor(atSec: 42));
      await pv.settle(tester);
      await shortcut(tester, LogicalKeyboardKey.keyL, shift: true);
      expect(calls.last.method, 'lyrics');
      await shortcut(tester, LogicalKeyboardKey.keyL, shift: true);
      expect(calls.last.method, 'hide');
      await shortcut(tester, LogicalKeyboardKey.keyM);
      final m = h.services.library.collection.moments.single;
      expect(m.ms, 42000);
      await tester.tap(find.byIcon(Icons.bookmark_rounded));
      await tester.pump();
      expect(h.backend.seeks.last.inSeconds, 42);
      h.backend.seeks.clear();
      await shortcut(tester, LogicalKeyboardKey.keyM, shift: true);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('0:42'),
        ),
      );
      await pv.settle(tester);
      expect(h.backend.seeks.last.inSeconds, 42);
      await tester.pump(const Duration(seconds: 8));
    },
  );

  testWidgets('Russian palette accepts English queries, arrows and Enter', (
    tester,
  ) async {
    final h = await pv.boot(
      tester,
      ThemeMode.light,
      size: const Size(760, 560),
    );
    h.services.studio.set('language', 2);
    await pv.settle(tester);
    await shortcut(tester, LogicalKeyboardKey.keyK);
    expect(find.text('Палитра команд'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await pv.settle(tester);
    expect(find.text('Любимые моменты'), findsOneWidget);
    await tester.tap(find.byType(CloseButton).last);
    await pv.settle(tester);
    await shortcut(tester, LogicalKeyboardKey.keyK);
    final field = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(field, 'studio');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await pv.settle(tester);
    expect(find.text('Орбита'), findsOneWidget);
  });

  testWidgets('Focus tools stay visible while hovered or keyboard focused', (
    tester,
  ) async {
    final h = await pv.boot(tester, ThemeMode.dark);
    await tester.runAsync(() => h.playHarbor());
    h.services.focus.enter();
    await pv.settle(tester);
    final tools = find.byType(FocusTools);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(tools));
    await tester.pump(const Duration(seconds: 5));
    await pv.settle(tester);
    expect(tools, findsOneWidget);
    final icon = find.descendant(of: tools, matching: find.byType(Icon)).first;
    Focus.of(tester.element(icon)).requestFocus();
    await tester.pump();
    await mouse.moveTo(const Offset(32, 200));
    await tester.pump(const Duration(seconds: 5));
    await pv.settle(tester);
    expect(tools, findsOneWidget);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.pump(const Duration(seconds: 5));
    await pv.settle(tester);
    expect(tools, findsNothing);
    await mouse.removePointer();
    h.services.focus.exit();
    await pv.settle(tester);
  });

  testWidgets('Focus tools, live meter, reduced motion and pinned controls', (
    tester,
  ) async {
    int calls = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      glowChannel,
      (call) async {
        calls++;
        return .5;
      },
    );
    final h = await pv.boot(tester, ThemeMode.dark);
    final app = h.services;
    await tester.runAsync(() => h.playHarbor());
    app.window.active.value = true;
    app.studio.replace({
      ...app.studio.values,
      'idle': 0,
      'sides': 0,
      'visual': 2,
      'shade': 30,
    });
    app.focus.enter();
    await pv.settle(tester);
    await tester.pump(const Duration(seconds: 6));
    expect(find.byType(FocusTools), findsOneWidget);
    expect(find.byType(GlowVisualizer), findsOneWidget);
    expect(calls, greaterThan(0));
    await pv.shoot(tester, h, 'focus', prefix: 'v220_');
    app.reduceMotion.set(true);
    await pv.settle(tester);
    final before = calls;
    await tester.pump(const Duration(seconds: 1));
    expect(calls, before);
    app.focus.exit();
    await pv.settle(tester);
    expect(find.byType(GlowVisualizer), findsNothing);
  });
}
