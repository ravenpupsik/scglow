import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app/app_services.dart';
import '../core/models.dart';
import '../player/player_controller.dart';
import 'cover_scene.dart';
import 'motion.dart';
import 'theme/tokens.dart';
import 'track_panel.dart';
import 'widgets/art_image.dart';

abstract final class FocusGeo {
  static const coverFrac = 0.48;
  static const maxSide = 520.0;
  static const radius = 22.0;
  static const thumbRadius = 8.0;
  static const thumb = 48.0;
  static const thumbX = 16.0;
  static const thumbY = 8.0;
  static const gap = 56.0;
  static const inset = 16.0;
  static const bottomMin = 24.0;
  static const halo = 1.6;
  static const haloAlpha = 0.55;
  static const shadowBlur = 40.0;
  static const shadowY = 16.0;
  static const panelWide = 756.0;
  static const panelWideAt = 1400.0;
  static const panelTop = 48.0;
  // The panel overlays the group when the left area is narrower than this.
  static const overlayAt = Dp.playerMinW + 2 * inset;
  static const overlayScrim = Color(0x66121317);

  // Previous / next previews behind the cover.
  static const sideScale = 0.78;
  static const sideStrip = 90.0;
  static const sideDrop = 20.0;
  static const sideAlpha = 0.85;
  static const sideDim = Color(0x33000000);
  static const sideGap = 32.0;

  // The bar is drawn Dp.playerH high. The group layout keeps reserving this
  // taller band so the cover and the capsule stay where they were.
  static const focusStats = 20.0;
  static const focusBarH = Dp.playerH + focusStats;

  static const enter = Duration(milliseconds: 540);
  static const exit = Duration(milliseconds: 300);
  static const glow = Duration(milliseconds: 400);
  static const hero = Duration(milliseconds: 380);
  static const heroDelay = Duration(milliseconds: 80);
  static const chrome = Duration(milliseconds: 220);
  static const chromeStep = Duration(milliseconds: 30);
  static const panelOpen = Duration(milliseconds: 280);
  static const panelClose = Duration(milliseconds: 240);
  static const reduced = Duration(milliseconds: 150);
  // Track switch: the stack slides, the capsule text follows.
  static const swap = Duration(milliseconds: 400);
  static const swapCurve = Curves.easeOutCubic;
  static const textSwap = Duration(milliseconds: 200);
  static const textShift = 10.0;

  static const brandInterval = Interval(0 / 540, 220 / 540, curve: Curves.easeInCubic);
  static const tabsInterval = Interval(30 / 540, 250 / 540, curve: Curves.easeInCubic);
  static const actionsInterval = Interval(60 / 540, 280 / 540, curve: Curves.easeInCubic);
  static const listInterval = Interval(90 / 540, 310 / 540, curve: Curves.easeInCubic);
  static const heroInterval = Interval(80 / 540, 460 / 540, curve: Curves.easeOutCubic);
  static const glowInterval = Interval(80 / 540, 480 / 540, curve: Curves.easeOutCubic);

  static double panelWidth(double windowWidth) =>
      windowWidth >= panelWideAt ? panelWide : Dp.panelNarrowW;

  static bool overlay(double windowWidth, double panelW) =>
      windowWidth - panelW - 2 * inset < overlayAt;

  static double capsuleWidth(double areaWidth) =>
      math.max(Dp.playerMinW, math.min(Dp.playerMaxW, areaWidth - 2 * inset));

  // Cover side in an area: min(48% H, 520), then fit width and the
  // cover+56+capsule group (capsule stays 24 dp from the bottom).
  static double side(Size window, {double? areaWidth}) {
    final area = areaWidth ?? window.width;
    var s = math.min(window.height * coverFrac, maxSide);
    s = math.min(s, math.max(0.0, area - inset));
    final maxCover = math.max(0.0, window.height - 2 * bottomMin - gap - focusBarH);
    return math.min(s, maxCover);
  }

  static String? artUrlOf(Track? t) {
    final u = t?.artworkUrl;
    return isDefaultArt(u) ? null : artUrl(u, ArtSize.t500);
  }

  static String? lowUrlOf(Track? t) {
    final u = t?.artworkUrl;
    return isDefaultArt(u) ? null : artUrl(u, ArtSize.t300);
  }

  static ImageProvider provider(String url) => ArtCache.override?.call(url) ?? CachedArt(url);
}

class FocusLayout {
  const FocusLayout({
    required this.size,
    required this.panelT,
    required this.side,
    required this.cover,
    required this.capsule,
    required this.panel,
    required this.leftWidth,
    required this.overlay,
    required this.capWidth,
  });

  final Size size;
  final double panelT;
  final double side;
  final Rect cover;
  final Rect capsule;
  final Rect panel;
  final double leftWidth;
  final bool overlay;
  final double capWidth;

  static FocusLayout of(Size size, {required double panelT}) {
    final w = size.width, h = size.height;
    final g = PanelGeo(size, 1);
    final restArea = g.panelOpenLeft - FocusGeo.inset;
    final overlay = restArea < FocusGeo.overlayAt;
    final panelRect =
        Rect.fromLTWH(g.panelOpenLeft, g.panelTop, g.panelWidth, g.panelBottom - g.panelTop);
    final openLeft = overlay ? w : restArea;
    final leftW = w + (openLeft - w) * panelT.clamp(0.0, 1.0);
    final area = leftW;
    final capW = FocusGeo.capsuleWidth(area);
    final s = FocusGeo.side(size, areaWidth: area);
    final groupH = s + FocusGeo.gap + FocusGeo.focusBarH;
    var top = (h - groupH) / 2;
    final maxTop = h - FocusGeo.bottomMin - groupH;
    top = top.clamp(math.min(FocusGeo.bottomMin, maxTop), math.max(0.0, maxTop));
    final cx = leftW / 2;
    final cover = Rect.fromLTWH(cx - s / 2, top, s, s);
    final capsule = Rect.fromLTWH(
        cx - capW / 2, top + s + FocusGeo.gap, capW, FocusGeo.focusBarH);
    return FocusLayout(
      size: size,
      panelT: panelT,
      side: s,
      cover: cover,
      capsule: capsule,
      panel: panelRect,
      leftWidth: leftW,
      overlay: overlay,
      capWidth: capW,
    );
  }

  // The side card is 0.78 of the cover and shows a 90 dp strip past the
  // cover edge, 20 dp lower; the centre offset follows from the strip.
  static Rect sideRect(Rect cover, {required bool left}) {
    final side = cover.width * FocusGeo.sideScale;
    final offset = cover.width / 2 + FocusGeo.sideStrip - side / 2;
    final cx = cover.center.dx + (left ? -offset : offset);
    return Rect.fromCenter(
      center: Offset(cx, cover.center.dy + FocusGeo.sideDrop),
      width: side,
      height: side,
    );
  }

  bool get sidesFit => leftWidth >= side + 2 * (FocusGeo.sideStrip + FocusGeo.sideGap);

  static Rect restCapsule(Size size, double capW) {
    return Rect.fromLTWH(
      (size.width - capW) / 2,
      size.height - Dp.playerBottom - Dp.playerH,
      capW,
      Dp.playerH,
    );
  }
}

enum FocusChromeLayer { brand, tabs, actions, list }

class FocusMotion extends InheritedWidget {
  const FocusMotion({
    super.key,
    required this.focus,
    required this.panel,
    required this.reduced,
    required this.chromeOffstage,
    required super.child,
  });

  final Animation<double> focus;
  final Animation<double> panel;
  final bool reduced;
  final bool chromeOffstage;

  static FocusMotion? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FocusMotion>();

  static FocusMotion of(BuildContext context) {
    final m = maybeOf(context);
    assert(m != null, 'FocusMotion not found');
    return m!;
  }

  bool get settled => !reduced && focus.value == 1 && !focus.isAnimating;

  Animation<double> chromeOf(FocusChromeLayer layer) {
    if (reduced) return focus;
    return CurvedAnimation(
      parent: focus,
      curve: switch (layer) {
        FocusChromeLayer.brand => FocusGeo.brandInterval,
        FocusChromeLayer.tabs => FocusGeo.tabsInterval,
        FocusChromeLayer.actions => FocusGeo.actionsInterval,
        FocusChromeLayer.list => FocusGeo.listInterval,
      },
    );
  }

  Animation<double> get hero {
    if (reduced) return focus;
    return CurvedAnimation(parent: focus, curve: FocusGeo.heroInterval);
  }

  Animation<double> get glowFade {
    if (reduced) return focus;
    return CurvedAnimation(parent: focus, curve: FocusGeo.glowInterval);
  }

  @override
  bool updateShouldNotify(FocusMotion old) =>
      old.focus != focus ||
      old.panel != panel ||
      old.reduced != reduced ||
      old.chromeOffstage != chromeOffstage;
}

class FocusChrome extends StatelessWidget {
  const FocusChrome({super.key, required this.layer, required this.child});

  final FocusChromeLayer layer;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final motion = FocusMotion.maybeOf(context);
    if (motion == null) return child;
    final anim = motion.chromeOf(layer);
    return AnimatedBuilder(
      animation: anim,
      builder: (context, child) {
        final t = anim.value.clamp(0.0, 1.0);
        Widget out = Opacity(opacity: 1 - t, child: child);
        if (!motion.reduced) {
          out = Transform.translate(offset: Offset(0, -8 * t), child: out);
          if (layer == FocusChromeLayer.list) {
            out = Transform.scale(scale: 1 - 0.02 * t, alignment: Alignment.topCenter, child: out);
          }
        }
        return IgnorePointer(ignoring: t > 0, child: ExcludeFocus(excluding: t > 0, child: out));
      },
      child: child,
    );
  }
}

class _Spec {
  const _Spec(this.id, this.url, this.low, this.raw);

  final int id;
  final String? url;
  final String? low;
  final String? raw;

  String get key => '$id|$url';
}

// One cover of the stack. [slot] is -1 for the previous track, 0 for the
// current one and 1 for the next; the card moves between slots and its look
// (scale, dim, alpha) follows from the distance to the centre.
class _Card {
  _Card(this.uid, this.spec, double slot, {double alpha = 1})
      : fromSlot = slot,
        toSlot = slot,
        fromAlpha = alpha,
        toAlpha = 1;

  final int uid;
  _Spec spec;
  double fromSlot, toSlot, fromAlpha, toAlpha;
  Widget? art;
  String? artKey;

  bool get leaving => toAlpha == 0;
}

// Always follows the player's own queue, not the track Focus opened with.
// The previous, current and next covers form a stack: on a change each card
// glides to its new slot from wherever it is, so a new click redirects it
// instead of queueing. [sharp] cross-fades the cached main-screen blur into
// the sharp stack; the shadow comes in with it.
class FocusCover extends StatefulWidget {
  const FocusCover({
    super.key,
    required this.player,
    required this.side,
    this.radius = FocusGeo.radius,
    this.glowOpacity = 1,
    this.sharp = 1,
    this.sides = 1,
    this.blur,
    this.onTap,
  });

  final PlayerController player;
  final double side;
  final double radius;
  final double glowOpacity;
  final double sharp;
  // 0 hides the previous and next covers (panel open or no room).
  final double sides;
  final Widget? blur;
  final VoidCallback? onTap;

  @override
  State<FocusCover> createState() => _FocusCoverState();
}

class _FocusCoverState extends State<FocusCover> with SingleTickerProviderStateMixin {
  late final AnimationController _ctl =
      AnimationController(vsync: this, duration: FocusGeo.swap)
        ..addStatusListener(_onStatus);
  final List<_Card> _cards = [];
  String? _shownArt;
  String? _wantKey;
  String? _curKey;
  int? _curId;
  int _dir = 0;
  int _uid = 0;
  AppServices? _app;

  bool get _reduced => _app?.reduceMotion.value ?? false;

  @override
  void initState() {
    super.initState();
    widget.player.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _app = AppScope.of(context);
    _sync(building: true);
  }

  @override
  void didUpdateWidget(FocusCover old) {
    super.didUpdateWidget(old);
    if (old.player != widget.player) {
      old.player.removeListener(_sync);
      widget.player.addListener(_sync);
      _sync(building: true);
    }
  }

  @override
  void dispose() {
    widget.player.removeListener(_sync);
    _ctl.dispose();
    super.dispose();
  }

  double get _e => _ctl.isAnimating ? FocusGeo.swapCurve.transform(_ctl.value) : 1.0;

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _cards.removeWhere((c) => c.leaving);
    for (final c in _cards) {
      c.fromSlot = c.toSlot;
      c.fromAlpha = c.toAlpha;
    }
    if (mounted) setState(() {});
  }

  _Spec? _specOf(Track? t) {
    if (t == null) return null;
    final url = FocusGeo.artUrlOf(t);
    return _Spec(t.id, url, url == null ? null : FocusGeo.lowUrlOf(t), t.artworkUrl);
  }

  void _sync({bool building = false}) {
    final q = widget.player.queue;
    final cur = _specOf(widget.player.current);
    final pi = q.previousIndex();
    final ni = q.nextIndex();
    final prev = cur == null || pi == null ? null : _specOf(q.trackAt(pi));
    final next = cur == null || ni == null ? null : _specOf(q.trackAt(ni));
    final key = '${prev?.key}/${cur?.key}/${next?.key}';
    if (key == _wantKey) return;
    _wantKey = key;
    final curChanged = cur?.key != _curKey;
    final sameTrack = cur != null && cur.id == _curId;
    var move = sameTrack ? TrackMove.fade : widget.player.lastMove;
    if (_reduced) move = TrackMove.fade;

    void commit() {
      _curKey = cur?.key;
      _curId = cur?.id;
      _shownArt = cur?.raw;
      if (building || !mounted) {
        _settle(prev, cur, next);
      } else {
        _retarget(prev, cur, next, move);
        setState(() {});
      }
    }

    final low = cur?.low;
    if (building || !curChanged || low == null) {
      commit();
      return;
    }
    precacheImage(FocusGeo.provider(low), context, onError: (_, _) {}).then((_) {
      if (mounted && _wantKey == key) commit();
    });
  }

  void _settle(_Spec? prev, _Spec? cur, _Spec? next) {
    _ctl.stop();
    _cards.clear();
    for (final (slot, spec) in [(-1.0, prev), (1.0, next), (0.0, cur)]) {
      if (spec != null) _cards.add(_Card(_uid++, spec, slot));
    }
  }

  void _retarget(_Spec? prev, _Spec? cur, _Spec? next, TrackMove move) {
    final e = _e;
    for (final c in _cards) {
      c.fromSlot = c.fromSlot + (c.toSlot - c.fromSlot) * e;
      c.fromAlpha = c.fromAlpha + (c.toAlpha - c.fromAlpha) * e;
    }
    final targets = move == TrackMove.backward
        ? [(0.0, cur), (-1.0, prev), (1.0, next)]
        : [(0.0, cur), (1.0, next), (-1.0, prev)];
    final used = <_Card>{};
    for (final (slot, spec) in targets) {
      if (spec == null) continue;
      _Card? hit;
      var best = double.infinity;
      for (final c in _cards) {
        if (used.contains(c) || c.leaving || c.spec.id != spec.id) continue;
        if (move == TrackMove.fade && (c.toSlot - slot).abs() > 0.01) continue;
        final d = (c.fromSlot - slot).abs();
        if (d < best) {
          best = d;
          hit = c;
        }
      }
      if (hit == null) {
        hit = _Card(_uid++, spec, slot, alpha: 0);
        _cards.add(hit);
      } else {
        hit.spec = spec;
      }
      hit.toSlot = slot;
      hit.toAlpha = 1;
      used.add(hit);
    }
    for (final c in _cards) {
      if (used.contains(c)) continue;
      c.toSlot = c.fromSlot;
      c.toAlpha = 0;
    }
    _dir = switch (move) {
      TrackMove.forward => 1,
      TrackMove.backward => -1,
      TrackMove.fade => 0,
    };
    _ctl.duration = _reduced ? FocusGeo.reduced : FocusGeo.swap * (_app?.studio.timeFactor ?? 1);
    _ctl.forward(from: 0);
  }

  Widget _artOf(_Card c, double s) {
    final key = '${c.spec.key}|$s';
    if (c.art != null && c.artKey == key) return c.art!;
    c.artKey = key;
    final spec = c.spec;
    return c.art = RepaintBoundary(
      child: SizedBox.square(
        dimension: s,
        child: spec.url == null
            ? ArtPlaceholder(size: s, radius: 0)
            : _CardArt(url: spec.url!, low: spec.low, side: s),
      ),
    );
  }

  Widget _cardAt(_Card c, double s, double e) {
    final p = c.fromSlot + (c.toSlot - c.fromSlot) * e;
    var a = c.fromAlpha + (c.toAlpha - c.fromAlpha) * e;
    if (c.leaving && p.abs() < 0.5) a = e < 1 ? 1 : 0;
    final ap = p.abs().clamp(0.0, 1.0);
    final scale = 1 - (1 - FocusGeo.sideScale) * ap;
    final offset = s / 2 + FocusGeo.sideStrip - s * FocusGeo.sideScale / 2;
    final visible = a *
        (1 - (1 - FocusGeo.sideAlpha) * ap) *
        (1 + (widget.sides.clamp(0.0, 1.0) - 1) * ap);
    final radius = (widget.radius + (FocusGeo.radius - widget.radius) * ap) / scale;
    return Positioned.fill(
      key: ValueKey(c.uid),
      child: IgnorePointer(
        child: Opacity(
          opacity: visible.clamp(0.0, 1.0),
          child: Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..translateByDouble(p.sign * ap * offset, ap * FocusGeo.sideDrop, 0, 1)
              ..scaleByDouble(scale, scale, 1, 1),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(radius),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _artOf(c, s),
                  if (ap > 0)
                    Opacity(
                      opacity: ap,
                      child: const ColoredBox(color: FocusGeo.sideDim),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stack(double s) {
    return AnimatedBuilder(
      animation: _ctl,
      builder: (context, _) {
        final e = _e;
        final order = [..._cards]..sort((a, b) {
            double pos(_Card c) =>
                (c.fromSlot + (c.toSlot - c.fromSlot) * e).abs();
            final byDistance = pos(b).compareTo(pos(a));
            if (byDistance != 0) return byDistance;
            return (b.leaving ? 1 : 0).compareTo(a.leaving ? 1 : 0);
          });
        return Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [for (final c in order) _cardAt(c, s, e)],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.side;
    final r = widget.radius;
    final scene = CoverSceneScope.maybeOf(context);
    final t = widget.sharp.clamp(0.0, 1.0);
    final blur = widget.blur;
    Widget art = DecoratedBox(
      key: const ValueKey('focus-cover'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(r),
        boxShadow: [
          BoxShadow(
            color: Color.fromRGBO(0, 0, 0, 0.35 * t),
            blurRadius: FocusGeo.shadowBlur,
            offset: const Offset(0, FocusGeo.shadowY),
          ),
        ],
      ),
      child: SizedBox.square(
        dimension: s,
        child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            if (blur != null && t < 1) Opacity(opacity: 1 - t, child: blur),
            Opacity(opacity: t, child: _stack(s)),
          ],
        ),
      ),
    );
    if (widget.onTap != null) {
      art = GestureDetector(onTap: widget.onTap, child: art);
    }
    return RepaintBoundary(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (scene != null)
            _Halo(
              art: scene.art,
              pulse: scene.pulse,
              side: s,
              url: _shownArt,
              opacity: widget.glowOpacity,
              dir: _dir,
            ),
          art,
        ],
      ),
    );
  }
}

class _CardArt extends StatelessWidget {
  const _CardArt({required this.url, required this.low, required this.side});

  final String url;
  final String? low;
  final double side;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (low != null)
          Image(
            image: FocusGeo.provider(low!),
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            errorBuilder: (context, _, _) => const SizedBox.shrink(),
          ),
        Image(
          key: ValueKey('focus-image|$url'),
          image: FocusGeo.provider(url),
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          frameBuilder: (context, child, frame, sync) => AnimatedOpacity(
            opacity: sync || frame != null ? 1 : 0,
            duration: MotionScope.duration(context, 250),
            child: child,
          ),
          errorBuilder: (context, _, _) => ArtPlaceholder(size: side, radius: 0),
        ),
      ],
    );
  }
}

// The glow of the current cover. A new glow grows in at the centre while the
// old one fades out and leaves with its cover; both are already rendered images.
class _Halo extends StatelessWidget {
  const _Halo({
    required this.art,
    required this.pulse,
    required this.side,
    required this.url,
    required this.opacity,
    required this.dir,
  });

  final ValueListenable<CoverArt?> art;
  final ValueListenable<PulseFrame> pulse;
  final double side;
  final String? url;
  final double opacity;
  final int dir;

  @override
  Widget build(BuildContext context) {
    final d = side * FocusGeo.halo;
    final shift = side / 2 + FocusGeo.sideStrip - side * FocusGeo.sideScale / 2;
    return Positioned(
      key: const ValueKey('focus-halo'),
      left: (side - d) / 2,
      top: (side - d) / 2,
      width: d,
      height: d,
      child: IgnorePointer(
        child: ValueListenableBuilder<CoverArt?>(
          valueListenable: art,
          builder: (context, a, _) {
            final glow = a != null && a.url == url ? a.glow : null;
            final nowKey = glow == null ? const ValueKey('halo-none') : ValueKey('halo|${a!.url}');
            Widget image = AnimatedSwitcher(
              duration: FocusGeo.swap,
              switchInCurve: FocusGeo.swapCurve,
              switchOutCurve: FocusGeo.swapCurve,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.center,
                children: [...previous, ?current],
              ),
              transitionBuilder: (child, anim) {
                final incoming = child.key == nowKey;
                return AnimatedBuilder(
                  animation: anim,
                  builder: (context, child) {
                    final v = anim.value;
                    final grow = FocusGeo.sideScale + (1 - FocusGeo.sideScale) * v;
                    final dx = incoming ? 0.0 : -dir * shift * (1 - v);
                    return Opacity(
                      opacity: v.clamp(0.0, 1.0),
                      child: Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..translateByDouble(dx, 0, 0, 1)
                          ..scaleByDouble(grow, grow, 1, 1),
                        child: child,
                      ),
                    );
                  },
                  child: child,
                );
              },
              child: glow == null
                  ? const SizedBox.shrink(key: ValueKey('halo-none'))
                  : Opacity(
                      key: nowKey,
                      opacity: opacity,
                      child: RawImage(
                        image: glow,
                        width: d,
                        height: d,
                        fit: BoxFit.fill,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
            );
            return ValueListenableBuilder<PulseFrame>(
              valueListenable: pulse,
              builder: (context, f, child) => Transform.scale(scale: f.scale, child: child),
              child: image,
            );
          },
        ),
      ),
    );
  }
}

// The hit area of the previous or next cover; the stack draws it. A click
// plays that track; Focus stays.
class FocusSide extends StatelessWidget {
  const FocusSide({
    super.key,
    required this.player,
    required this.previous,
  });

  final PlayerController player;
  final bool previous;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final q = player.queue;
        final i = previous ? q.previousIndex() : q.nextIndex();
        if (i == null || i >= q.length) return const SizedBox.shrink();
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => player.playAt(i),
          ),
        );
      },
    );
  }
}
