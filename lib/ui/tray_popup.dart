import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/app_services.dart';
import '../app/ui_state.dart';
import '../core/diag_log.dart';
import '../platform/window_service.dart';
import '../player/play_queue.dart';
import 'format.dart';
import 'player_dock.dart';
import 'strings.dart';
import 'theme/tokens.dart';
import 'top_bar.dart';
import 'widgets/art_image.dart';
import 'widgets/icons.dart';

part 'tray_panel.dart';

enum _Control {
  pin,
  dismiss,
  like,
  seek,
  shuffle,
  previous,
  play,
  next,
  repeat,
  mute,
  volume,
  queue,
  lyrics,
  sleep,
  show,
  quit,
}

/// Paint on demand without waiting for a frame from the hidden main window.
/// Only one image transfer can be in flight, even while dragging a slider.
class TrayPopup {
  TrayPopup(this.app);

  final AppServices app;
  static const _channel = TrayService.channel;
  int? _session;
  double _scale = 1;
  bool _dirty = false;
  bool _drawing = false;
  int? _trackId;
  String? _artUrl;
  ui.Image? _cover;
  _Control? _hover;
  _Control? _pressed;
  _Control? _focus;
  double? _drag;
  int _wheel = 0;
  bool _liking = false;
  bool _pinned = false;

  late final _changes = Listenable.merge([
    app.player,
    app.player.duration,
    app.player.sleep,
    app.desktopLyrics,
    app.library,
    app.studio,
    app.theme,
  ]);

  void handle(MethodCall call) {
    if (call.method == 'closed') {
      if (call.arguments == _session) _close();
      return;
    }
    final args = call.arguments as List;
    final id = args[0] as int;
    if (call.method == 'open' || call.method == 'resize') {
      if (call.method == 'open') {
        _close();
        _session = id;
        _changes.addListener(_sync);
        app.player.position.addListener(_tick);
      } else if (_session != id) {
        return;
      }
      final dpi = args[1] as int;
      final fit = math.min(
        (args[2] as int) / _Panel.width,
        (args[3] as int) / _Panel.maxHeight,
      );
      _scale = math.min(
        fit,
        (dpi == 0 ? 1.0 : dpi / 96) * app.uiScale.value.factor,
      );
      _sync();
    } else if (call.method == 'input' && id == _session) {
      _input(args[1] as String, args[2] as int, args[3] as int);
    }
  }

  void _close() {
    if (_session == null) return;
    _session = null;
    _pinned = false;
    _changes.removeListener(_sync);
    app.player.position.removeListener(_tick);
    _hover = _focus = _pressed = null;
    _trackId = null;
    _drag = null;
    _wheel = 0;
    _artUrl = null;
    _cover?.dispose();
    _cover = null;
  }

  int _second = -1;
  void _tick() {
    final second = app.player.position.value.inSeconds;
    if (_second == second) return;
    _second = second;
    _invalidate();
  }

  void _sync() {
    final track = app.player.current;
    _second = app.player.position.value.inSeconds;
    if (_trackId != track?.id) {
      _trackId = track?.id;
      _pressed = _hover = _focus = null;
      _drag = null;
    }
    final url = artUrl(track?.artworkUrl, ArtSize.t300);
    if (_artUrl != url) {
      _artUrl = url;
      _cover?.dispose();
      _cover = null;
      if (url != null && !isDefaultArt(url)) unawaited(_loadCover(url));
    }
    _invalidate();
  }

  Future<void> _loadCover(String url) async {
    final session = _session;
    try {
      final bytes = await ArtCache.load(url);
      if (_session != session || url != _artUrl) return;
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 160,
        targetHeight: 160,
      );
      try {
        final image = (await codec.getNextFrame()).image;
        if (_session != session || url != _artUrl) {
          image.dispose();
          return;
        }
        _cover?.dispose();
        _cover = image;
        _invalidate();
      } finally {
        codec.dispose();
      }
    } catch (_) {
      // An offline track or a broken cover keeps the note placeholder.
    }
  }

  void _invalidate() {
    _dirty = true;
    if (!_drawing) unawaited(_draw());
  }

  Future<void> _draw() async {
    _drawing = true;
    try {
      while (_dirty && _session != null) {
        final id = _session!;
        _dirty = false;
        try {
          final panel = _Panel(this);
          final w = (_Panel.width * _scale).round();
          final h = (panel.height * _scale).round();
          final recorder = ui.PictureRecorder();
          panel.paint(Canvas(recorder)..scale(_scale));
          final picture = recorder.endRecording();
          final ui.Image image;
          try {
            image = await picture.toImage(w, h);
          } finally {
            picture.dispose();
          }
          try {
            final data = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );
            if (_session != id) continue;
            await _channel.invokeMethod<void>('frame', [
              id,
              w,
              h,
              Uint8List.sublistView(data!),
              _hover != null || _pressed != null,
            ]);
          } finally {
            image.dispose();
          }
        } catch (e, st) {
          DiagLog.error('tray', e, st);
          if (_session == id) {
            _close();
            await _channel.invokeMethod<void>('fallback', id);
          }
        }
      }
    } finally {
      _drawing = false;
    }
  }

  void _input(String type, int x, int y) {
    final p = app.player;
    final panel = _Panel(this);
    final pos = Offset(x / _scale, y / _scale) - _Panel.origin;
    final hit = panel.hit(pos);
    switch (type) {
      case 'cancel':
        _pressed = _hover = null;
        _drag = null;
      case 'leave':
        if (_hover == null) return;
        _hover = null;
      case 'move':
      case 'down':
      case 'up':
        if (type == 'move' && _hover == hit && _pressed == null) return;
        _focus = null;
        _hover = hit;
        if (type == 'down') _pressed = hit;
        final target = _pressed;
        if (target == _Control.volume || target == _Control.seek) {
          final bar = panel.bounds(target!);
          final value = ((pos.dx - bar.left) / bar.width).clamp(0.0, 1.0);
          _drag = value;
          if (target == _Control.volume) {
            final volume = (100 * value).roundToDouble();
            if (volume != p.volume || p.muted && volume > 0) {
              p.setVolume(volume);
            }
          } else if (type == 'up' && panel.enabled(target)) {
            p.seek(p.duration.value * value);
          }
        }
        if (type == 'up') {
          _pressed = null;
          _drag = null;
          if (target != null && target == hit) _activate(target);
        }
      case 'wheel':
        if (!p.hasTrack) return;
        _wheel += x;
        final steps = _wheel ~/ 120;
        _wheel -= steps * 120;
        if (steps != 0) p.setVolume((p.muted ? 0.0 : p.volume) + steps * 5);
        return;
      case 'tab':
      case 'back':
        final list = _Control.values.where(panel.enabled).toList();
        final i = _focus == null ? -1 : list.indexOf(_focus!);
        _focus =
            list[(type == 'tab' ? i + 1 : math.max(0, i) - 1) % list.length];
        _hover = null;
      case 'enter':
        _activate(_focus ?? (p.hasTrack ? _Control.play : _Control.show));
      case 'play':
        _activate(_Control.play);
      case 'left':
      case 'right':
      case 'louder':
      case 'softer':
        if (!p.hasTrack) return;
        final step = type == 'left' || type == 'softer' ? -5 : 5;
        if (type == 'louder' || type == 'softer' || _focus == _Control.volume) {
          p.setVolume((p.muted ? 0.0 : p.volume) + step);
        } else if (panel.enabled(_Control.seek)) {
          final ms = p.position.value.inMilliseconds + step * 1000;
          p.seek(
            Duration(
              milliseconds: ms.clamp(0, p.duration.value.inMilliseconds),
            ),
          );
        }
        return;
    }
    _invalidate();
  }

  void _activate(_Control target) {
    if (!_Panel(this).enabled(target)) return;
    final p = app.player;
    switch (target) {
      case _Control.pin:
        _pinned = !_pinned;
        unawaited(
          _channel.invokeMethod<void>(_pinned ? 'pin' : 'unpin', _session),
        );
      case _Control.dismiss:
        unawaited(_channel.invokeMethod<void>('hide', _session));
        _close();
      case _Control.play:
        p.togglePlay();
      case _Control.previous:
        p.previous();
      case _Control.next:
        p.next();
      case _Control.shuffle:
        p.toggleShuffle();
      case _Control.repeat:
        p.cycleRepeat();
      case _Control.mute:
        p.toggleMute();
      case _Control.sleep:
        if (p.sleep.active) {
          p.sleep.cancel();
        } else {
          p.sleep.start(const Duration(minutes: 30));
        }
      case _Control.lyrics:
        app.desktopLyrics.set(!app.desktopLyrics.value);
      case _Control.like:
        if (_liking) return;
        _liking = true;
        app.library.toggleLike(p.current!).whenComplete(() => _liking = false);
      case _Control.queue:
      case _Control.show:
      case _Control.quit:
        if (!_pinned || target == _Control.quit) {
          unawaited(_channel.invokeMethod<void>('hide', _session));
          _close();
        }
        if (target == _Control.quit) {
          app.window.quit();
          return;
        }
        if (target == _Control.queue) {
          app.focus.exit();
          app.panel.close();
          app.nav.go(const QueueRoute());
        }
        app.window.showWindow();
      case _Control.seek:
      case _Control.volume:
        break;
    }
  }
}
