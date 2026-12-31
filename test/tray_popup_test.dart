import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scglow/app/ui_state.dart';
import 'package:scglow/platform/window_service.dart';
import 'package:scglow/player/play_queue.dart';
import 'package:scglow/ui/tray_popup.dart';
import 'package:scglow/ui/widgets/art_image.dart';

import 'previews/preview_test.dart' show Harness, loadFonts;
import 'support/fakes.dart' show track;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Harness h;
  late TrayPopup popup;
  late List<MethodCall> calls;
  late Completer<void> drawn;
  late Completer<void> secondFrame;

  setUpAll(loadFonts);
  setUp(() async {
    h = Harness();
    await h.setUp(ThemeMode.dark);
    h.services.studio.set('language', 2);
    popup = TrayPopup(h.services);
    calls = [];
    drawn = Completer();
    secondFrame = Completer();
    messenger.setMockMethodCallHandler(TrayService.channel, (call) async {
      calls.add(call);
      if (calls.length == 2) secondFrame.complete();
      if (!drawn.isCompleted) drawn.complete();
      return null;
    });
    final client = ArtCache.client;
    ArtCache.client = MockClient(
      (_) async => http.Response.bytes(
        await File('test/previews/covers/harbor.png').readAsBytes(),
        200,
      ),
    );
    addTearDown(() {
      ArtCache.client.close();
      ArtCache.client = client;
      messenger.setMockMethodCallHandler(TrayService.channel, null);
      h.services.player.dispose();
    });
  });

  void open(int id, {int dpi = 96}) =>
      popup.handle(MethodCall('open', [id, dpi, 1920, 1080]));
  void send(String type, [int x = 0, int y = 0, int id = 1]) =>
      popup.handle(MethodCall('input', [id, type, x, y]));
  void click(int x, int y) {
    send('down', x, y);
    send('up', x, y);
  }

  test('idle tray is compact and ignores playback and stale events', () async {
    open(1);
    await drawn.future.timeout(const Duration(seconds: 5));
    expect(calls.last.method, 'frame');
    final frame = calls.last.arguments as List;
    expect(frame.take(3), [1, 376, 196]);
    expect((frame[3] as Uint8List).length, 376 * 196 * 4);
    await _preview('idle', frame);
    send('play');
    expect(h.backend.opened, isEmpty);
    popup.handle(const MethodCall('closed', 1));
    open(2);
    send('wheel', 120);
    expect(h.services.player.volume, 70);
    popup.handle(const MethodCall('closed', 2));
  });

  test('scaled controls, seeking, queue navigation and dismissal', () async {
    await h.playHarbor(repeatOff: true);
    final p = h.services.player;
    open(1, dpi: 144);
    await drawn.future.timeout(const Duration(seconds: 5));
    expect(calls.last.method, 'frame');
    expect((calls.last.arguments as List).take(3), [1, 564, 534]);
    click(102, 287);
    expect(p.shuffle, isTrue);
    click(462, 287);
    expect(p.repeat, LoopMode.all);
    send('down', 120, 219);
    send('move', 170, 219);
    expect(h.backend.seeks, isEmpty);
    send('up', 282, 219);
    expect(h.backend.seeks.last, const Duration(seconds: 111));
    click(102, 356);
    expect(p.muted, isTrue);
    click(275, 356);
    expect(p.volume, 50);
    send('wheel', 120);
    expect(p.volume, 55);
    click(282, 287);
    await Future<void>.delayed(Duration.zero);
    expect(p.playing, isFalse);
    click(282, 411);
    expect(h.services.nav.route, isA<QueueRoute>());
    expect(calls.last.method, 'hide');
    final count = calls.length;
    p.position.value = const Duration(seconds: 20);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(calls, hasLength(count));
  });

  test('live cover and theme change while the tray is visible', () async {
    await h.playHarbor();
    open(1);
    await drawn.future.timeout(const Duration(seconds: 5));
    await secondFrame.future.timeout(const Duration(seconds: 5));
    expect(calls.last.method, 'frame');
    await _preview('night', calls.last.arguments as List);
    drawn = Completer();
    h.services.theme.set(ThemeMode.light);
    await drawn.future.timeout(const Duration(seconds: 5));
    await _preview('light', calls.last.arguments as List);
    popup.handle(const MethodCall('closed', 1));
  });

  test(
    'pin keeps controls available, adapts to monitor changes and dismisses',
    () async {
      await h.playHarbor();
      open(1);
      await secondFrame.future.timeout(const Duration(seconds: 5));
      click(149, 37);
      expect(calls.last.method, 'pin');
      click(233, 314);
      expect(h.services.player.sleep.active, isTrue);
      click(233, 314);
      expect(h.services.player.sleep.active, isFalse);
      click(42, 314);
      expect(calls.where((c) => c.method == 'hide'), isEmpty);
      popup.handle(const MethodCall('resize', [1, 144, 1920, 1080]));
      click(501, 56);
      expect(calls.last.method, 'hide');
    },
  );

  test('long metadata, keyboard controls and end of queue', () async {
    final p = h.services.player;
    p.queue.setTracks([
      track(
        7,
        title: 'Очень длинное название композиции & продолжение',
        artist: 'Первый исполнитель, второй исполнитель и друзья',
      ),
    ]);
    p.duration.value = const Duration(hours: 1, minutes: 13);
    open(1);
    await drawn.future.timeout(const Duration(seconds: 5));
    expect(calls.last.method, 'frame');
    await _preview('long', calls.last.arguments as List);
    send('right');
    expect(p.position.value, const Duration(seconds: 5));
    send('left');
    send('left');
    expect(p.position.value, Duration.zero);
    click(250, 191);
    expect(h.backend.opened, isEmpty);
    send('back');
    send('back');
    send('enter');
    expect(calls.last.method, 'hide');
  });
}

// Export the same RGBA frame passed to UpdateLayeredWindow for visual review.
Future<void> _preview(String name, List frame) async {
  final output = Platform.environment['PREVIEW_OUT'];
  if (output == null) return;
  final rendered = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    frame[3] as Uint8List,
    frame[1] as int,
    frame[2] as int,
    ui.PixelFormat.rgba8888,
    rendered.complete,
  );
  final image = await rendered.future;
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  await Directory(output).create(recursive: true);
  await File('$output/tray_$name.png')
      .writeAsBytes(Uint8List.sublistView(png!));
}
