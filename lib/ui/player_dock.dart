import 'strings.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app/app_services.dart';
import '../app/marks.dart';
import '../core/models.dart';
import '../player/play_queue.dart';
import '../player/player_controller.dart';
import 'cover_scene.dart';
import 'focus_view.dart';
import 'experience.dart' show showMoments;
import 'format.dart';
import 'player_glass.dart';
import 'theme/tokens.dart';
import 'widgets/art_image.dart';
import 'widgets/buttons.dart';
import 'widgets/icons.dart';
import 'widgets/interactive.dart';
import 'widgets/marquee_text.dart';
import 'widgets/track_row.dart';

const _controlShadow = Shadow(
  color: Color(0x88000000),
  offset: Offset(0, 1),
  blurRadius: 2,
);

abstract final class PlayerGeo {
  static const coverX = 16.0;
  static const centerY = Dp.playerH / 2;
  static const coverY = centerY - Dp.playerCover / 2;
  static const transportY = 29.0;
  static const textX = coverX + Dp.playerCover + 11;

  // Dead zone around controls, so a near miss never toggles the panel.
  static const guard = 8.0;

  static const offsets = [-82.0, -46.0, 0.0, 46.0, 82.0];

  static const seekY = Dp.playerH - 19;
  static const timeGap = 8.0;
  static const volRight = 16.0;

  static double width(double window) => FocusGeo.capsuleWidth(window);

  static final _widths = <String,double>{};
  static final _digits = RegExp(r'\d');
  static double timeW(int durationMs) {
    final t = formatMs(durationMs).replaceAll(_digits, '0');
    return _widths.putIfAbsent(t, () => _measure(t));
  }

  static double _measure(String t) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: AgType.tnum(11, const Color(0xFF000000))),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    final width = tp.width.ceilToDouble();
    tp.dispose();
    return width;
  }
}

class FloatingPlayer extends StatelessWidget {
  const FloatingPlayer({super.key, required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AgColors.of(context);
    final player = app.player;
    final w = width;
    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: Listenable.merge([
          player,
          app.library,
          app.details,
          app.focus,
          app.lyrics,
        ]),
        builder: (context, _) {
          final track = player.current;
          final idle = track == null;
          const barH = Dp.playerH;
          const seekY = PlayerGeo.seekY;
          const lyricsSize = 32.0;
          // Reserve a minimum hit area for all five transport buttons on narrow windows.
          final gutter = math.max(196.0, w * .275);
          final rightGutter = math.min(gutter, w - gutter - 204);
          final mid = (w + gutter - rightGutter) / 2;
          const ty = PlayerGeo.transportY;
          Widget at(int i, double size, Widget child) => Positioned(
            left: mid + PlayerGeo.offsets[i] - size / 2,
            top: ty - size / 2,
            child: child,
          );
          final textRight = gutter - 6;
          final volX = w - PlayerGeo.volRight - Dp.volW;
          final lyricsX = volX - 48 - lyricsSize;
          const controlY = PlayerGeo.centerY;
          final timeW = PlayerGeo.timeW(track?.durationMs ?? 0);
          final inset = timeW + PlayerGeo.timeGap;
          final seekX = gutter + inset;
          final seekRight = rightGutter + inset;
          final comments = idle
              ? const <TrackComment>[]
              : app.details.of(track).comments ?? const <TrackComment>[];
          const g = PlayerGeo.guard;
          final transportL = mid + PlayerGeo.offsets.first - _btn / 2 - g;
          final hasLyrics = app.lyrics.lyrics != null;
          final transportR = mid + PlayerGeo.offsets.last + _btn / 2 + g;
          return SizedBox(
            width: w,
            height: barH,
            child: MouseRegion(
              cursor: idle ? MouseCursor.defer : SystemMouseCursors.click,
              child: GestureDetector(
                key: const ValueKey('capsule-body'),
                behavior: HitTestBehavior.opaque,
                onTap: idle
                    ? null
                    : () {
                        final m = FocusMotion.maybeOf(context);
                        if (m != null && m.focus.value > 0 && m.focus.value < 1) {
                          return;
                        }
                        app.panel.toggle();
                      },
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: IgnorePointer(
                        child: _PlayerGlass(
                          hasTrack: !idle,
                          playCenter: Offset(mid, ty),
                          inFocus: app.focus.isOn,
                        ),
                      ),
                    ),
                    if (!idle) ...[
                      Positioned(
                        left: transportL,
                        width: transportR - transportL,
                        top: math.max(0.0, ty - Dp.playBtn / 2 - g),
                        height: Dp.playBtn + 2 * g,
                        child: const _Guard(),
                      ),
                      Positioned(
                        left: lyricsX - g,
                        right: PlayerGeo.volRight - g,
                        top: controlY - 22,
                        height: 44,
                        child: const _Guard(),
                      ),
                      Positioned(
                        left: seekX - g,
                        right: seekRight - g,
                        top: seekY - SeekLine.zone / 2 - 2,
                        height: SeekLine.zone + 4,
                        child: const _Guard(),
                      ),
                    ],
                    Positioned(
                      left: PlayerGeo.coverX,
                      top: PlayerGeo.coverY,
                      child: idle
                          ? const ArtPlaceholder(size: Dp.playerCover)
                          : _CoverToggle(track: track, on: app.focus.isOn),
                    ),
                    Positioned(
                      left: PlayerGeo.textX,
                      top: controlY - 36,
                      height: 72,
                      width: math.max(0.0, textRight - PlayerGeo.textX),
                      child: _TrackSwap(
                        id: track?.id,
                        player: player,
                        enabled: app.focus.isOn && !app.reduceMotion.value,
                        child: _NowPlaying(track: track),
                      ),
                    ),
                    at(
                      0,
                      _btn,
                      ModeToggle(
                        glyph: AgGlyph.shuffle,
                        on: !idle && player.shuffle,
                        onTap: idle ? null : player.toggleShuffle,
                        semanticLabel: idle
                            ? null
                            : (player.shuffle ? 'Shuffle on' : 'Shuffle off'),
                      ),
                    ),
                    at(
                      1,
                      _btn,
                      PlainIcon(
                        glyph: AgGlyph.prev,
                        color: c.ink,
                        onTap: idle ? null : player.previous,
                        semanticLabel: idle ? null : 'Previous',
                      ),
                    ),
                    at(
                      2,
                      Dp.playBtn,
                      PlayDrop(
                        playing: !idle && player.playing,
                        onTap: idle ? null : player.togglePlay,
                      ),
                    ),
                    at(
                      3,
                      _btn,
                      PlainIcon(
                        glyph: AgGlyph.next,
                        color: c.ink,
                        onTap: idle ? null : player.next,
                        semanticLabel: idle ? null : 'Next',
                      ),
                    ),
                    at(
                      4,
                      _btn,
                      ModeToggle(
                        glyph: AgGlyph.repeat,
                        on: !idle && player.repeat != LoopMode.off,
                        one: !idle && player.repeat == LoopMode.one,
                        onTap: idle ? null : player.cycleRepeat,
                        semanticLabel: idle
                            ? null
                            : switch (player.repeat) {
                                LoopMode.off => 'Repeat off',
                                LoopMode.all => 'Repeat all',
                                LoopMode.one => 'Repeat one',
                              },
                      ),
                    ),
                    Positioned(
                      left: lyricsX,
                      top: controlY - lyricsSize / 2,
                      child: Semantics(
                        toggled: app.lyrics.isOpen,
                        enabled: hasLyrics,
                        child: IgnorePointer(
                          ignoring: !hasLyrics,
                          child: IconBtn(
                            glyph: AgGlyph.lyrics,
                            color: !hasLyrics
                                ? c.disabled
                                : app.lyrics.isOpen ? c.ink : c.ink2,
                            onTap: hasLyrics ? app.toggleLyrics : null,
                            semanticLabel: !hasLyrics
                                ? 'Lyrics unavailable'
                                : app.lyrics.isOpen ? 'Hide lyrics' : 'Show lyrics',
                            size: lyricsSize,
                            iconSize: 17,
                            tile: true,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: volX - 38,
                      top: controlY - 7,
                      child: Container(width: 1, height: 14, color: c.ink.withValues(alpha: .18)),
                    ),
                    Positioned(
                      left: volX - 22 - 6,
                      top: controlY - 15,
                      child: PlainIcon(
                        glyph: player.muted ? AgGlyph.mute : AgGlyph.volume,
                        color: c.ink2,
                        size: 30,
                        iconSize: 18,
                        onTap: idle ? null : player.toggleMute,
                        semanticLabel: idle
                            ? null
                            : (player.muted ? 'Unmute' : 'Mute'),
                      ),
                    ),
                    Positioned(
                      left: volX,
                      top: controlY - 10,
                      width: Dp.volW,
                      height: 20,
                      child: VolumeLine(
                        value: idle || player.muted ? 0 : player.volume / 100,
                        enabled: !idle,
                        onChanged: (v) => player.setVolume(v * 100),
                      ),
                    ),
                    Positioned(
                      left: gutter,
                      width: timeW + 2,
                      top: seekY - 8,
                      height: 16,
                      child: _TimeText(
                        player: player,
                        idle: idle,
                        position: true,
                      ),
                    ),
                    Positioned(
                      left: seekX,
                      right: seekRight,
                      top: seekY - SeekLine.zone / 2,
                      height: SeekLine.zone,
                      child: SeekLine(
                        player: player,
                        enabled: !idle,
                        comments: comments,
                        fallbackMs: track?.durationMs ?? 0,
                        tipLift: seekY - SeekLine.zone / 2,
                      ),
                    ),
                    if (track != null)
                      Positioned(
                        left: seekX,
                        right: seekRight,
                        top: seekY - 13,
                        height: 11,
                        child: _MomentTicks(track),
                      ),
                    Positioned(
                      right: rightGutter,
                      width: timeW + 2,
                      top: seekY - 8,
                      height: 16,
                      child: _TimeText(
                        player: player,
                        idle: idle,
                        position: false,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static const _btn = 30.0;
}

class _MomentTicks extends StatelessWidget {
  const _MomentTicks(this.track);
  final Track track;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final player = app.player;
    final col = app.library.collection;
    return ListenableBuilder(
      listenable: Listenable.merge([col,player.duration]),
      builder: (context, _) {
        final times = [for(final m in col.moments) if(m.id == track.id) m.ms]..sort();
        if (times.isEmpty) return const SizedBox.shrink();
        final duration = player.duration.value.inMilliseconds;
        final total = duration > 0 ? duration : track.durationMs;
        return LayoutBuilder(builder: (context, box) {
          final groups = clusterMarks(times, total, box.maxWidth, merge: 14);
          return Stack(clipBehavior: Clip.none,children:[
            for(final g in groups)
              Positioned(left:g.x-7,width:14,top:0,bottom:0,child: MouseRegion(
                cursor:SystemMouseCursors.click,
                child:GestureDetector(
                  behavior:HitTestBehavior.opaque,
                  onTap: () {
                    if(g.count>1){
                      showMoments(context);
                    }else{
                      player.playMoment(track, Duration(milliseconds: times[g.first]));
                    }
                  },
                  child:Icon(g.count>1 ? Icons.bookmarks_rounded : Icons.bookmark_rounded,
                    color:AgColors.of(context).accent,size:11,
                    semanticLabel:'${context.tr("Favorite moments")} · ${formatMs(times[g.first])}'),
                ),
              )),
          ]);
        });
      },
    );
  }
}

class _PlayerGlass extends StatelessWidget {
  const _PlayerGlass({required this.hasTrack, required this.inFocus, required this.playCenter});

  final Offset playCenter;

  final bool hasTrack;
  final bool inFocus;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    final app = AppScope.of(context);
    final art = CoverSceneScope.maybeOf(context)?.art;
    Widget glass(Color? tint) => CustomPaint(
      painter: PlayerGlassPainter(
        night: c.isNight,
        playCenter: playCenter,
        hasTrack: hasTrack,
        coverTint: tint,
      ),
    );
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Dp.rPlayer),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: c.isNight ? 0.45 : 0.19),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: inFocus && art != null
            ? ListenableBuilder(
                listenable: Listenable.merge([app.tint, art]),
                builder: (context, _) =>
                    glass(app.tint.value ? art.value?.dominant : null),
              )
            : glass(null),
      ),
    );
  }
}

class _CoverToggle extends StatelessWidget {
  const _CoverToggle({required this.track, required this.on});

  static const _radius = 12.0;
  final Track track;
  final bool on;

  // Enters Focus. Inside Focus the capsule never exits it; only Esc or a
  // click on the cover does.
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AgColors.of(context);
    return Interactive(
      onTap: app.focus.enter,
      semanticLabel: on ? null : 'Focus mode',
      builder: (context, s) => FocusRing(
        show: s.focused,
        radius: _radius,
        child: Container(
          key: const ValueKey('capsule-cover'),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_radius),
            boxShadow: const [
              BoxShadow(color: Color(0x55000000), blurRadius: 8),
            ],
          ),
          foregroundDecoration: ShapeDecoration(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(_radius),
              side: BorderSide(
                color: on ? c.coverRim : const Color(0x339AB4C9),
              ),
            ),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0x55FFFFFF),
                Color(0x00FFFFFF),
                Color(0x00FFFFFF),
                Color(0x22000000),
              ],
              stops: [0, 0.12, 0.90, 1],
            ),
          ),
          child: ArtImage(
            url: track.artworkUrl,
            size: Dp.playerCover,
            radius: _radius,
            artSize: ArtSize.t300,
          ),
        ),
      ),
    );
  }
}

// Swallows taps next to a control so they neither toggle the panel nor miss.
class _Guard extends StatelessWidget {
  const _Guard();

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        child: const MouseRegion(cursor: SystemMouseCursors.basic),
      );
}

class ModeToggle extends StatelessWidget {
  const ModeToggle({
    super.key,
    required this.glyph,
    required this.on,
    required this.onTap,
    this.one = false,
    this.semanticLabel,
  });

  final AgGlyph glyph;
  final bool on;
  final bool one;
  final VoidCallback? onTap;
  final String? semanticLabel;

  static const size = 30.0;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return Interactive(
      onTap: onTap,
      semanticLabel: semanticLabel,
      builder: (context, s) {
        final col = onTap == null
            ? c.disabled
            : on || s.hovered
            ? c.ink
            : c.ink2;
        return FocusRing(
          show: s.focused,
          radius: Dp.rIconBtn,
          child: SizedBox.square(
            dimension: size,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: AgIcon(
                    glyph,
                    color: col,
                    size: Dp.transportIcon,
                    shadow: c.isNight && onTap != null ? _controlShadow : null,
                  ),
                ),
                if (one)
                  Positioned(
                    left: size / 2 + Dp.transportIcon / 2 - 1 - 4,
                    top: 5,
                    width: 8,
                    child: Text(
                      '1',
                      textAlign: TextAlign.center,
                      style: AgType.ui(9, col, weight: 700).copyWith(height: 1),
                    ),
                  ),
                if (on && onTap != null)
                  Positioned(
                    left: size / 2 - 2,
                    top: size / 2 + 14,
                    child: Container(
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: col,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: col.withValues(alpha: 0.5),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// In Focus the title and artist of the old track slide 10 px and fade out the
// way the stack moved, and the new ones come in from the other side.
class _TrackSwap extends StatefulWidget {
  const _TrackSwap({
    required this.id,
    required this.player,
    required this.enabled,
    required this.child,
  });

  final int? id;
  final PlayerController player;
  final bool enabled;
  final Widget child;

  @override
  State<_TrackSwap> createState() => _TrackSwapState();
}

class _TrackSwapState extends State<_TrackSwap> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl =
      AnimationController(vsync: this, duration: FocusGeo.textSwap, value: 1);
  Widget? _old;
  double _dir = 0;

  @override
  void didUpdateWidget(_TrackSwap old) {
    super.didUpdateWidget(old);
    if (old.id == widget.id) return;
    final move = widget.player.lastMove;
    if (widget.enabled && old.id != null && widget.id != null && move != TrackMove.fade) {
      _old = old.child;
      _dir = move == TrackMove.forward ? 1 : -1;
      _ctl.duration = FocusGeo.textSwap * AppScope.of(context).studio.timeFactor;
      _ctl.forward(from: 0);
    } else {
      _old = null;
      _ctl.value = 1;
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctl,
      builder: (context, _) {
        final t = FocusGeo.swapCurve.transform(_ctl.value);
        final old = _old;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            if (old != null && t < 1)
              IgnorePointer(
                child: Opacity(
                  opacity: 1 - t,
                  child: Transform.translate(
                    offset: Offset(-_dir * FocusGeo.textShift * t, 0),
                    child: old,
                  ),
                ),
              ),
            Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(_dir * FocusGeo.textShift * (1 - t), 0),
                child: widget.child,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _NowPlaying extends StatelessWidget {
  const _NowPlaying({required this.track});

  final Track? track;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = AgColors.of(context);
    final track = this.track;
    if (track == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Text(context.tr('Nothing playing'), style: AgType.ui(14, c.disabled, weight: 600)),
      );
    }
    return Row(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              final small = box.maxWidth < 260;
              final title = AgType.ui(small ? 14 : 15, c.ink, weight: 700)
                  .copyWith(height: 1.18, letterSpacing: -.3);
              return Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MarqueeText(track.title, style: title, maxLines: 2),
                  const SizedBox(height: 3),
                  ArtistName(
                    track: track,
                    style: AgType.ui(small ? 12 : 13, c.ink2),
                    maxLines: 2,
                  ),
                ],
              );
            },
          ),
        ),
        GestureDetector(
          key: const ValueKey('heart-guard'),
          behavior: HitTestBehavior.opaque,
          onTap: () {},
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: HeartButton(
              liked: app.library.isLiked(track),
              size: 20,
              glyphSize: 24,
              glossy: true,
              onTap: () => app.library.toggleLike(track),
            ),
          ),
        ),
      ],
    );
  }
}

class PlainIcon extends StatelessWidget {
  const PlainIcon({
    super.key,
    required this.glyph,
    required this.color,
    required this.onTap,
    this.size = 30,
    this.iconSize = Dp.transportIcon,
    this.semanticLabel,
  });

  final AgGlyph glyph;
  final Color color;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return Interactive(
      onTap: onTap,
      semanticLabel: semanticLabel,
      builder: (context, s) => FocusRing(
        show: s.focused,
        radius: Dp.rIconBtn,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: AgIcon(
              glyph,
              color: onTap == null
                  ? c.disabled
                  : s.pressed
                  ? c.ink2
                  : s.hovered
                  ? c.ink
                  : color,
              size: iconSize,
              shadow: c.isNight && onTap != null ? _controlShadow : null,
            ),
          ),
        ),
      ),
    );
  }
}

class PlayDrop extends StatelessWidget {
  const PlayDrop({super.key, required this.playing, this.onTap});

  final bool playing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    final enabled = onTap != null;
    return Interactive(
      onTap: onTap,
      semanticLabel: enabled ? (playing ? 'Pause' : 'Play') : null,
      builder: (context, s) => FocusRing(
        show: s.focused,
        radius: Dp.playBtn / 2,
        child: RepaintBoundary(
          child: CustomPaint(
            size: const Size.square(Dp.playBtn),
            painter: PlayDropPainter(
              colors: c,
              playing: playing,
              strength: enabled ? 1.0 : 0.45,
              shade: s.pressed
                  ? -1
                  : s.hovered
                      ? 1
                      : 0,
            ),
          ),
        ),
      ),
    );
  }
}

class PlayDropPainter extends CustomPainter {
  PlayDropPainter({
    required this.colors,
    required this.playing,
    this.strength = 1,
    this.shade = 0,
  });

  final AgColors colors;
  final bool playing;

  final double strength;

  final int shade;

  @override
  void paint(Canvas canvas, Size size) {
    final c = colors;
    final d = size.width;
    final rect = Offset.zero & size;
    Color a(Color col) => col.withValues(alpha: col.a * strength);
    canvas.drawOval(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            a(c.dropTop.withValues(alpha: 0.92)),
            a(c.dropMid.withValues(alpha: 0.85)),
            a(c.dropBottom.withValues(alpha: 0.94)),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(rect),
    );
    if (shade != 0) {
      canvas.drawOval(
        rect,
        Paint()
          ..color = (shade > 0 ? Colors.white : Colors.black).withValues(
            alpha: 0.08 * strength,
          ),
      );
    }
    canvas.drawOval(
      rect.deflate(1),
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.48, -0.85),
          radius: 0.78,
          colors: [
            a(const Color(0xB3FFFFFF)),
            a(c.dropHighlight),
            Colors.transparent,
          ],
          stops: const [0, 0.26, 1],
        ).createShader(rect),
    );
    final glint = Rect.fromLTWH(d * 0.12, d * 0.12, d * 0.57, d * 0.24);
    canvas.save();
    canvas.clipPath(Path()..addOval(rect.deflate(1)));
    canvas.rotate(-0.20);
    canvas.drawOval(
      glint.shift(Offset(-d * 0.04, d * 0.06)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [a(const Color(0x83FFFFFF)), Colors.transparent],
        ).createShader(glint),
    );
    canvas.restore();
    canvas.drawOval(
      rect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            a(c.dropMid == AgColors.night.dropMid || c.dropMid == AgColors.light.dropMid ? const Color(0xCCFF9F9B) : Color.lerp(c.dropMid, Colors.white, .5)!),
            a(c.dropRim),
            a(Colors.white.withValues(alpha: 0.24)),
          ],
        ).createShader(rect),
    );
    final glyph = Paint()..color = a(c.dropGlyph);
    final s = d * 0.95;
    final cx = d / 2, cy = d / 2;
    if (playing) {
      final bw = s * 0.14, gap = s * 0.12, h = s * 0.42;
      for (final x in [cx - gap / 2 - bw, cx + gap / 2]) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x, cy - h / 2, bw, h),
            Radius.circular(bw * 0.3),
          ),
          glyph,
        );
      }
    } else {
      final h = s * 0.42, w = h * 0.9;
      final x0 = cx - w * 0.38;
      final path = Path()
        ..moveTo(x0, cy - h / 2)
        ..lineTo(x0 + w, cy)
        ..lineTo(x0, cy + h / 2)
        ..close();
      canvas.drawPath(
        path,
        glyph
          ..strokeJoin = StrokeJoin.round
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = glyph.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeJoin = StrokeJoin.round,
      );
    }
  }

  @override
  bool shouldRepaint(PlayDropPainter old) =>
      old.playing != playing ||
      old.strength != strength ||
      old.shade != shade ||
      old.colors != colors;
}

class SeekLine extends StatefulWidget {
  const SeekLine({
    super.key,
    required this.player,
    required this.enabled,
    this.comments = const [],
    this.fallbackMs = 0,
    this.tipLift = 0,
  });

  final PlayerController player;
  final bool enabled;

  final List<TrackComment> comments;

  final int fallbackMs;

  final double tipLift;

  static const zone = 14.0;

  static const mergeDp = 8.0;

  @override
  State<SeekLine> createState() => _SeekLineState();
}

class _SeekLineState extends State<SeekLine> {
  bool _hover = false;
  double? _hoverX;
  double? _drag;

  List<MarkGroup> _groups = const [];
  List<TrackComment>? _sourceComments;
  List<TrackComment> _timedComments = const [];
  double _groupsW = -1;
  int _groupsTotal = -1;
  bool _overMarks = false;

  List<MarkGroup> _groupsFor(double w, int total) {
    if (!identical(_sourceComments, widget.comments)) {
      _sourceComments = widget.comments;
      _timedComments = widget.comments.where((c) => c.atMs != null).toList()
        ..sort((a, b) => a.atMs!.compareTo(b.atMs!));
      _groupsTotal = -1;
    }
    if (w != _groupsW || total != _groupsTotal) {
      _groupsW = w;
      _groupsTotal = total;
      final times = [for (final comment in _timedComments) comment.atMs!];
      _groups = clusterMarks(
        times,
        total,
        w,
        merge: SeekLine.mergeDp,
        maxGroups: 1 << 20,
      );
    }
    return _groups;
  }

  MarkGroup? _hit(List<MarkGroup> groups, double? x) {
    if (x == null) return null;
    MarkGroup? best;
    var bestD = 6.0;
    for (final g in groups) {
      final d = (g.x - x).abs();
      if (d <= bestD) {
        best = g;
        bestD = d;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    final p = widget.player;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        double frac(double x) => (x / w).clamp(0.0, 1.0);
        void seek(double f) => p.seek(
          Duration(milliseconds: (p.duration.value.inMilliseconds * f).round()),
        );
        final active = widget.enabled && (_hover || _drag != null);
        return MouseRegion(
          cursor: widget.enabled ? SystemMouseCursors.click : MouseCursor.defer,
          onEnter: (e) => setState(() {
            _hover = true;
            _hoverX = e.localPosition.dx;
            _overMarks = e.localPosition.dy >= SeekLine.zone / 2 + 3;
          }),
          onHover: (e) => setState(() {
            _hoverX = e.localPosition.dx;
            _overMarks = e.localPosition.dy >= SeekLine.zone / 2 + 3;
          }),
          onExit: (_) => setState(() {
            _hover = false;
            _hoverX = null;
          }),
          child: ValueListenableBuilder<Duration>(
            valueListenable: p.duration,
            builder: (context, dur, _) {
              final d = dur.inMilliseconds;
              final total = d > 0 ? d : widget.fallbackMs;
              final groups = widget.enabled
                  ? _groupsFor(w, total)
                  : const <MarkGroup>[];
              final mark = _drag == null && _hover && _overMarks
                  ? _hit(groups, _hoverX)
                  : null;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: widget.enabled
                    ? (e) {
                        final m = e.localPosition.dy >= SeekLine.zone / 2 + 3
                            ? _hit(groups, e.localPosition.dx)
                            : null;
                        if (m != null) {
                          p.seek(
                            Duration(
                              milliseconds: _timedComments[m.first].atMs!,
                            ),
                          );
                        } else {
                          seek(frac(e.localPosition.dx));
                        }
                      }
                    : null,
                onHorizontalDragStart: widget.enabled
                    ? (e) => setState(() => _drag = frac(e.localPosition.dx))
                    : null,
                onHorizontalDragUpdate: widget.enabled
                    ? (e) => setState(() => _drag = frac(e.localPosition.dx))
                    : null,
                onHorizontalDragEnd: widget.enabled
                    ? (_) {
                        final f = _drag;
                        setState(() => _drag = null);
                        if (f != null) seek(f);
                      }
                    : null,
                child: ValueListenableBuilder<Duration>(
                  valueListenable: p.position,
                  builder: (context, pos, _) {
                    final f = (_drag ?? (d <= 0 ? 0.0 : pos.inMilliseconds / d))
                        .clamp(0.0, 1.0);
                    final tipF =
                        _drag ?? (_hoverX == null ? f : frac(_hoverX!));
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: SeekPainter(
                              fraction: widget.enabled ? f : 0,
                              hover: active,
                              rest: c.barRest,
                              played: c.barPlayed,
                              knob: c.ink,
                              band: c.hitZone,
                              marks: [for (final g in groups) g.x],
                              markColor: c.ink2,
                              night: c.isNight,
                              enabled: widget.enabled,
                            ),
                          ),
                        ),
                        if (active && mark == null)
                          Positioned(
                            left: (tipF * w - 30).clamp(-12.0, w - 48),
                            width: 60,
                            bottom: SeekLine.zone / 2 + 8,
                            child: IgnorePointer(
                              child: Center(
                                child: SeekTip(ms: (d * tipF).round()),
                              ),
                            ),
                          ),
                        if (mark != null)
                          Positioned(
                            left: mark.x - 108,
                            width: 216,
                            bottom: SeekLine.zone + widget.tipLift + 4,
                            child: IgnorePointer(
                              child: Center(
                                child: CountTip(
                                  count: mark.count,
                                  comment: _timedComments[mark.first],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class CountTip extends StatelessWidget {
  const CountTip({super.key, required this.count, required this.comment});

  final int count;
  final TrackComment comment;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return CustomPaint(
      painter: _CaretPainter(fill: c.menuFill, rim: c.rim),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: c.menuFill,
          border: Border.all(color: c.rim),
          borderRadius: BorderRadius.circular(Dp.rTooltip),
          boxShadow: c.menuShadows,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${formatMs(comment.atMs!)}  ·  ${count == 1 ? '1 comment' : '$count comments'}',
              maxLines: 1,
              style: AgType.ui(11, c.ink2, weight: 600),
            ),
            if (comment.body.trim().isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                comment.body.trim(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AgType.ui(12, c.ink),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CaretPainter extends CustomPainter {
  _CaretPainter({required this.fill, required this.rim});

  final Color fill, rim;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final path = Path()
      ..moveTo(cx - 5, size.height - 1)
      ..lineTo(cx + 5, size.height - 1)
      ..lineTo(cx, size.height + 4)
      ..close();
    canvas.drawPath(path, Paint()..color = Color.alphaBlend(fill, rim));
  }

  @override
  bool shouldRepaint(_CaretPainter old) => old.fill != fill || old.rim != rim;
}

class SeekTip extends StatelessWidget {
  const SeekTip({super.key, required this.ms});

  final int ms;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return Container(
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.tipFill,
        border: Border.all(color: c.rim),
        borderRadius: BorderRadius.circular(Dp.rTooltip),
      ),
      child: Text(formatMs(ms), style: AgType.ui(11, c.ink, weight: 600)),
    );
  }
}

class SeekPainter extends CustomPainter {
  SeekPainter({
    required this.fraction,
    required this.hover,
    required this.rest,
    required this.played,
    required this.knob,
    required this.band,
    this.marks = const [],
    this.markColor = const Color(0x00000000),
    this.night = false,
    this.enabled = true,
  });

  final double fraction;
  final bool hover;
  final Color rest, played, knob, band;

  final List<double> marks;
  final Color markColor;
  final bool night, enabled;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    if (hover) {
      canvas.drawRRect(
        RRect.fromLTRBR(
          0,
          cy - Dp.seekHit / 2,
          size.width,
          cy + Dp.seekHit / 2,
          const Radius.circular(4),
        ),
        Paint()..color = band,
      );
    }
    final t = hover ? Dp.seekHover : Dp.seek;
    final r = Radius.circular(t / 2);
    canvas.drawRRect(
      RRect.fromLTRBR(0, cy - t / 2, size.width, cy + t / 2, r),
      Paint()..color = rest,
    );
    final x = size.width * fraction;
    if (x > 0) {
      final playedRect = Rect.fromLTRB(0, cy - t / 2, x, cy + t / 2);
      final fill = RRect.fromRectAndRadius(playedRect, r);
      final sheen = Color.lerp(played, Colors.white, night ? 0.85 : 0.34)!;
      final gleam = Color.lerp(played, Colors.black, night ? 0.23 : 0.02)!;
      if (enabled) {
        canvas.drawRRect(
          fill,
          Paint()
            ..color = played.withValues(alpha: night ? 0.32 : 0.18)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0),
        );
      }
      canvas.drawRRect(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [sheen, played, gleam],
            stops: const [0, 0.48, 1],
          ).createShader(playedRect),
      );
      if (enabled && !hover) {
        canvas.drawCircle(
          Offset((x - 1.5).clamp(0.0, size.width), cy),
          1.45,
          Paint()..color = sheen,
        );
      }
    }
    if (marks.isNotEmpty) {
      final mp = Paint()..color = markColor;
      final halo = Paint()
        ..color = markColor.withValues(alpha: night ? 0.42 : 0.18)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8);
      final pin = Paint()
        ..color = Colors.white.withValues(alpha: night ? 0.7 : 0.55);
      for (final mx in marks) {
        final dot = Offset(mx, cy + 5);
        canvas.drawCircle(dot, 2.3, halo);
        canvas.drawCircle(dot, 1.6, mp);
        canvas.drawCircle(dot.translate(-0.35, -0.44), 0.52, pin);
      }
    }
    if (hover) {
      canvas.drawCircle(Offset(x, cy), Dp.seekThumb / 2, Paint()..color = knob);
    }
  }

  @override
  bool shouldRepaint(SeekPainter old) =>
      old.fraction != fraction ||
      old.hover != hover ||
      old.rest != rest ||
      old.played != played ||
      old.knob != knob ||
      old.band != band ||
      old.night != night ||
      old.enabled != enabled ||
      old.markColor != markColor ||
      !listEquals(old.marks, marks);
}

class _TimeText extends StatelessWidget {
  const _TimeText(
      {required this.player, required this.idle, required this.position});

  final PlayerController player;
  final bool idle;
  final bool position;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    final align = position ? Alignment.centerLeft : Alignment.centerRight;
    Widget text(String t, Color col) => FittedBox(
          fit: BoxFit.scaleDown,
          alignment: align,
          child: Text(t, maxLines: 1, softWrap: false, style: AgType.tnum(11, col)),
        );
    if (idle) return Align(alignment: align, child: text('0:00', c.disabled));
    return Align(
      alignment: align,
      child: ValueListenableBuilder<Duration>(
        valueListenable: position ? player.position : player.duration,
        builder: (context, d, _) => text(formatDuration(d), c.ink2),
      ),
    );
  }
}

class VolumeLine extends StatelessWidget {
  const VolumeLine({
    super.key,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final double value;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        void set(double dx) => onChanged((dx / w).clamp(0.0, 1.0));
        return MouseRegion(
          cursor: enabled ? SystemMouseCursors.click : MouseCursor.defer,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: enabled ? (d) => set(d.localPosition.dx) : null,
            onHorizontalDragUpdate: enabled
                ? (d) => set(d.localPosition.dx)
                : null,
            child: CustomPaint(
              size: Size(w, box.maxHeight),
              painter: SeekPainter(
                fraction: value,
                hover: false,
                rest: c.barRest,
                played: enabled ? c.barPlayed : c.disabled,
                knob: c.ink,
                band: c.hitZone,
                night: c.isNight,
                enabled: enabled,
              ),
            ),
          ),
        );
      },
    );
  }
}
