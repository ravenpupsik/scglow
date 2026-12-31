part of 'tray_popup.dart';

/// All coordinates are logical pixels relative to the inside of the shadow.
class _Panel {
  _Panel(this.popup);
  final TrayPopup popup;
  AppServices get app => popup.app;
  static const origin = Offset(12, 12);
  static const width = 376.0;
  static const maxHeight = 356.0;
  double get height => app.player.hasTrack ? maxHeight : 196;
  double get footer => height - 54;
  late final _Control? hot = popup._focus ?? popup._hover;
  late final bool ru =
      (app.studio.locale ?? ui.PlatformDispatcher.instance.locale)
          .languageCode ==
      'ru';
  String tr(String s) => translateLabel(s, russian: ru);

  bool enabled(_Control k) {
    final p = app.player;
    return switch (k) {
      _Control.show || _Control.quit || _Control.pin => true,
      _Control.dismiss => popup._pinned,
      _Control.like =>
        p.hasTrack &&
            app.library.userId != null &&
            p.current!.isLocal == app.library.local,
      _Control.next => p.queue.nextIndex() != null,
      _Control.seek =>
        p.hasTrack && !p.loading && p.duration.value > Duration.zero,
      _Control.play => p.hasTrack && !p.loading,
      _ => p.hasTrack,
    };
  }

  Rect bounds(_Control k) {
    Rect button(double x, double y, [double size = 40]) =>
        Rect.fromCenter(center: Offset(x, y), width: size, height: size);
    final inset = app.player.duration.value.inHours > 0 ? 74.0 : 60.0;
    return switch (k) {
      _Control.pin => button(137, 25, 30),
      _Control.dismiss => button(322, 25, 30),
      _Control.like => button(316, 82),
      _Control.seek => Rect.fromLTRB(inset, 120, 352 - inset, 148),
      _Control.shuffle => button(56, 179),
      _Control.previous => button(114, 179, 44),
      _Control.play => button(176, 179, 48),
      _Control.next => button(238, 179, 44),
      _Control.repeat => button(296, 179),
      _Control.mute => button(30, 225, 34),
      _Control.volume => const Rect.fromLTRB(56, 211, 286, 239),
      _Control.queue => const Rect.fromLTWH(12, 245, 328, 34),
      _Control.show => Rect.fromLTWH(12, footer - 18, 150, 36),
      _Control.lyrics => button(183, footer, 34),
      _Control.sleep => button(221, footer, 34),
      _Control.quit => Rect.fromLTWH(248, footer - 18, 92, 36),
    };
  }

  _Control? hit(Offset pos) {
    for (final k in _Control.values) {
      if (enabled(k) && bounds(k).contains(pos)) return k;
    }
    return null;
  }

  late final AgColors c = switch (app.theme.value) {
    ThemeMode.dark => AgColors.night,
    ThemeMode.light => AgColors.light,
    ThemeMode.system =>
      ui.PlatformDispatcher.instance.platformBrightness == Brightness.dark
          ? AgColors.night
          : AgColors.light,
  }.styled(app.studio);
  late Canvas canvas;

  void paint(Canvas target) {
    canvas = target..translate(origin.dx, origin.dy);
    final box = Rect.fromLTWH(0, 0, 352, height - 24);
    final shape = RRect.fromRectAndRadius(
      box,
      const Radius.circular(Dp.rPlayer),
    );
    canvas.drawRRect(
      shape.shift(const Offset(0, 3)),
      Paint()
        ..color = c.menuShadow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawRRect(
      shape,
      Paint()..color = Color.alphaBlend(c.menuFill, c.bg),
    );
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(
      box,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                c.accent.withValues(alpha: c.isNight ? .14 : .08),
                c.accent.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCircle(center: const Offset(72, 65), radius: 205),
            ),
    );
    final dots = Paint()..color = c.ink.withValues(alpha: .075);
    for (double y = 6; y < 118; y += 10) {
      for (double x = 6; x < 352; x += 10) {
        canvas.drawCircle(Offset(x, y), .65, dots);
      }
    }
    canvas.restore();
    canvas.drawRRect(
      shape.deflate(.5),
      Paint()
        ..color = c.rim
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    _paintAt(MarkPainter(c.wordmark), const Offset(28, 25), 18);
    _text('scglow', 44, 25, 114, AgType.doto(20, c.wordmark));
    _button(
      _Control.pin,
      AgGlyph.pin,
      22,
      color: popup._pinned ? c.accent : c.ink2,
    );
    if (popup._pinned) _button(_Control.dismiss, AgGlyph.close, 22);
    _track();
    if (app.player.hasTrack) _player();
    canvas.drawLine(
      Offset(18, footer - 23),
      Offset(334, footer - 23),
      Paint()
        ..color = c.hairline
        ..strokeWidth = 1,
    );
    _button(_Control.show, AgGlyph.show, 22, x: 32);
    _text(
      tr('Open scglow'),
      51,
      footer,
      110,
      AgType.ui(13, c.ink, weight: 600),
    );
    if (app.player.hasTrack) {
      _button(
        _Control.lyrics,
        AgGlyph.lyrics,
        22,
        color: app.desktopLyrics.value ? c.accent : c.ink2,
      );
      _button(
        _Control.sleep,
        AgGlyph.moon,
        22,
        color: app.player.sleep.active ? c.accent : c.ink2,
      );
    }
    final quitColor = hot == _Control.quit ? c.closeHover : c.ink2;
    _button(_Control.quit, AgGlyph.logout, 22, x: 267, color: quitColor);
    _text(
      tr('Quit'),
      331,
      footer,
      52,
      AgType.ui(13, quitColor, weight: 500),
      right: true,
    );
    final focus = popup._focus;
    if (focus != null && enabled(focus)) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(bounds(focus), const Radius.circular(12)),
        Paint()
          ..color = c.focus
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  void _track() {
    final p = app.player;
    final track = p.current;
    final liked = track != null && app.library.isLiked(track);
    if (track != null || hot == _Control.pin || hot == _Control.dismiss) {
      final label = switch (hot) {
        _Control.pin => popup._pinned ? 'Unpin' : 'Pin above windows',
        _Control.dismiss => 'Close',
        _Control.lyrics =>
          app.desktopLyrics.value ? 'Hide desktop lyrics' : 'Desktop Lyrics',
        _Control.sleep => p.sleep.active ? 'Cancel timer' : 'Pause in 30 min',
        _Control.like => liked ? 'Unlike' : 'Like',
        _Control.shuffle => p.shuffle ? 'Shuffle on' : 'Shuffle off',
        _Control.previous => 'Previous track',
        _Control.next => 'Next',
        _Control.play => p.playing ? 'Pause' : 'Play',
        _Control.repeat => switch (p.repeat) {
          LoopMode.one => 'Repeat one',
          LoopMode.all => 'Repeat all',
          LoopMode.off => 'Repeat off',
        },
        _Control.mute => p.muted ? 'Unmute' : 'Mute',
        _Control.seek => 'Seek',
        _Control.volume => 'Volume',
        _Control.queue => 'Queue',
        _ when p.sleep.afterTrack => 'End of this track',
        _ when p.sleep.active =>
          '${tr("Sleep timer")}  ·  ${formatDuration(p.sleep.remaining)}',
        _ =>
          p.loading
              ? 'Loading…'
              : p.playing
              ? 'Now playing'
              : 'Paused',
      };
      final right = popup._pinned ? 300.0 : 332.0;
      final length = _text(
        tr(label),
        right,
        25,
        right - 166,
        AgType.ui(11, c.ink2, weight: 550),
        right: true,
      );
      canvas.drawCircle(
        Offset(right - 10 - length, 25),
        3,
        Paint()..color = p.playing ? c.accent : c.muted,
      );
    }
    const tile = Rect.fromLTWH(20, 52, 60, 60);
    final clip = RRect.fromRectAndRadius(tile, const Radius.circular(12));
    final cover = popup._cover;
    if (cover == null) {
      canvas.drawRRect(clip, Paint()..color = c.artTile);
      _paintAt(AgIconPainter(AgGlyph.note, c.artNote), tile.center, 32);
    } else {
      canvas.save();
      canvas.clipRRect(clip);
      paintImage(canvas: canvas, rect: tile, image: cover, fit: BoxFit.cover);
      canvas.restore();
    }
    canvas.drawRRect(
      clip.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = c.rim,
    );
    final max = enabled(_Control.like) ? 199.0 : 238.0;
    _text(
      track?.title ?? tr('Nothing playing'),
      94,
      track == null ? 82 : 71,
      max,
      AgType.ui(16, c.ink, weight: 650),
    );
    if (track != null) {
      _text(track.artistName, 94, 94, max, AgType.ui(13, c.artist));
      if (enabled(_Control.like)) {
        _button(
          _Control.like,
          liked ? AgGlyph.heart : AgGlyph.heartOutline,
          26,
          color: liked ? c.accent : c.ink2,
        );
      }
    }
  }

  void _player() {
    final p = app.player;
    final duration = p.duration.value;
    final fraction = duration.inMilliseconds > 0
        ? (p.position.value.inMilliseconds / duration.inMilliseconds).clamp(
            0.0,
            1.0,
          )
        : 0.0;
    final progress = popup._pressed == _Control.seek
        ? popup._drag ?? fraction
        : fraction;
    final time = AgType.tnum(11, c.ink2);
    final space = bounds(_Control.seek).left - 24;
    _text(formatDuration(duration * progress), 20, 134, space, time);
    _text(formatDuration(duration), 332, 134, space, time, right: true);
    _bar(_Control.seek, progress);
    _button(_Control.shuffle, AgGlyph.shuffle, 24, active: p.shuffle);
    _button(_Control.previous, AgGlyph.prev, 29);
    _paintAt(
      PlayDropPainter(
        colors: c,
        playing: p.playing,
        strength: p.loading ? .55 : 1,
        shade: popup._pressed == _Control.play
            ? -1
            : hot == _Control.play
            ? 1
            : 0,
      ),
      bounds(_Control.play).center,
      hot == _Control.play ? 46 : 44,
    );
    _button(_Control.next, AgGlyph.next, 29);
    _button(
      _Control.repeat,
      p.repeat == LoopMode.one ? AgGlyph.repeatOne : AgGlyph.repeat,
      23,
      active: p.repeat != LoopMode.off,
    );
    _button(_Control.mute, p.muted ? AgGlyph.mute : AgGlyph.volume, 22);
    final volume = p.muted ? 0.0 : p.volume / 100;
    _bar(_Control.volume, volume);
    _text('${(volume * 100).round()}%', 332, 225, 42, time, right: true);
    _button(_Control.queue, AgGlyph.list, 21, x: 30, color: c.ink2);
    final q = p.queue;
    final next = q.nextIndex(auto: true);
    final count = _text(
      '${q.index + 1} / ${q.length}',
      332,
      262,
      100,
      time,
      right: true,
    );
    final label = next == null
        ? tr('End of queue')
        : '${tr("Up next")}  ·  ${q.trackAt(next).title}';
    _text(label, 49, 262, 270 - count, AgType.ui(12, c.ink2, weight: 500));
  }

  void _bar(_Control k, double value) {
    final b = bounds(k);
    final x = b.left + b.width * value;
    final y = b.center.dy;
    final pen = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(b.centerLeft, b.centerRight, pen..color = c.barRest);
    final active = hot == k || popup._pressed == k;
    final fill = active ? c.accent : c.barPlayed;
    if (value > 0) {
      canvas.drawLine(b.centerLeft, Offset(x, y), pen..color = fill);
    }
    if (active || k == _Control.volume) {
      canvas.drawCircle(Offset(x, y), active ? 5 : 4, Paint()..color = fill);
    }
  }

  void _button(
    _Control k,
    AgGlyph glyph,
    double size, {
    double? x,
    Color? color,
    bool? active,
  }) {
    final b = bounds(k);
    if (hot == k) {
      final fill = k == _Control.quit
          ? c.closeHover.withValues(alpha: .11)
          : popup._pressed == k
          ? c.pressed
          : c.hover;
      canvas.drawRRect(
        RRect.fromRectAndRadius(b, const Radius.circular(12)),
        Paint()..color = fill,
      );
    }
    final center = Offset(x ?? b.center.dx, b.center.dy);
    final ink = !enabled(k)
        ? c.disabled.withValues(alpha: .55)
        : color ?? (active == false && hot != k ? c.muted : c.ink);
    _paintAt(
      AgIconPainter(glyph, ink, glossyHeart: glyph == AgGlyph.heart),
      center,
      size,
    );
    if (active == true) {
      canvas.drawCircle(
        center + const Offset(0, 15),
        2,
        Paint()..color = c.accent,
      );
    }
  }

  void _paintAt(CustomPainter painter, Offset center, double size) {
    canvas.save();
    canvas.translate(center.dx - size / 2, center.dy - size / 2);
    painter.paint(canvas, Size.square(size));
    canvas.restore();
  }

  double _text(
    String value,
    double x,
    double y,
    double max,
    TextStyle style, {
    bool right = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: value.replaceAll('\n', ' '), style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: max);
    final width = painter.width;
    painter.paint(
      canvas,
      Offset(right ? x - width : x, y - painter.height / 2),
    );
    painter.dispose();
    return width;
  }
}
