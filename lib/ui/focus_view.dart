import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/models.dart';
import '../player/player_controller.dart';
import 'cover_scene.dart';
import 'theme/tokens.dart';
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

  // Extra band under the transport so Focus can show the count row
  // without covering the seek bar. The resting capsule stays Dp.playerH.
  static const focusStats = 20.0;
  static const focusBarH = Dp.playerH + focusStats;
  static const focusStatsTop = 50.0;
  static const focusStatsH = 18.0;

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
  static const swap = Duration(milliseconds: 600);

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
    final pw = FocusGeo.panelWidth(w);
    final overlay = FocusGeo.overlay(w, pw);
    final panelRect = Rect.fromLTWH(w - FocusGeo.inset - pw, FocusGeo.panelTop, pw, h - FocusGeo.panelTop - FocusGeo.inset);
    final openLeft = overlay ? w : w - pw - 2 * FocusGeo.inset;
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

// Always follows the player's current track, not the one Focus opened with.
// The sharp cover switches over 600 ms (an AnimatedSwitcher keyed by track id)
// with a soft glow of its own colours under it. [sharp] cross-fades the cached
// main-screen blur into the sharp cover; the shadow comes in with it.
class FocusCover extends StatefulWidget {
  const FocusCover({
    super.key,
    required this.player,
    required this.side,
    this.radius = FocusGeo.radius,
    this.glowOpacity = 1,
    this.sharp = 1,
    this.blur,
    this.onTap,
  });

  final PlayerController player;
  final double side;
  final double radius;
  final double glowOpacity;
  final double sharp;
  final Widget? blur;
  final VoidCallback? onTap;

  @override
  State<FocusCover> createState() => _FocusCoverState();
}

class _FocusCoverState extends State<FocusCover> {
  String? _shownKey, _shownUrl, _shownLow, _shownArt;
  String? _want;

  @override
  void initState() {
    super.initState();
    widget.player.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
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
    super.dispose();
  }

  void _sync({bool building = false}) {
    final t = widget.player.current;
    final raw = t?.artworkUrl;
    final url = FocusGeo.artUrlOf(t);
    final low = FocusGeo.lowUrlOf(t);
    final key = t == null ? null : '${t.id}|$url';
    if (key == _want) return;
    _want = key;
    if (url == null || low == null) {
      _shownKey = key;
      _shownUrl = null;
      _shownLow = null;
      _shownArt = raw;
      if (!building && mounted) setState(() {});
      return;
    }
    precacheImage(FocusGeo.provider(low), context, onError: (_, _) {}).then((_) {
      if (mounted && _want == key) {
        setState(() {
          _shownKey = key;
          _shownUrl = url;
          _shownLow = low;
          _shownArt = raw;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.side;
    final r = widget.radius;
    final url = _shownUrl;
    final scene = CoverSceneScope.maybeOf(context);
    Widget art = AnimatedSwitcher(
      duration: FocusGeo.swap,
      switchInCurve: Curves.linear,
      switchOutCurve: const Threshold(0),
      child: url == null
          ? ArtPlaceholder(key: ValueKey('focus-placeholder|$_shownKey'), size: s, radius: r)
          : _SharpCover(key: ValueKey(_shownKey), url: url, low: _shownLow, side: s, radius: r),
    );
    final t = widget.sharp.clamp(0.0, 1.0);
    final blur = widget.blur;
    art = DecoratedBox(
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
          fit: StackFit.expand,
          children: [
            if (blur != null && t < 1) Opacity(opacity: 1 - t, child: blur),
            Opacity(opacity: t, child: art),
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
            _Halo(art: scene.art, pulse: scene.pulse, side: s, url: _shownArt, opacity: widget.glowOpacity),
          art,
        ],
      ),
    );
  }
}

class _SharpCover extends StatelessWidget {
  const _SharpCover({
    super.key,
    required this.url,
    required this.low,
    required this.side,
    required this.radius,
  });

  final String url;
  final String? low;
  final double side;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox.square(
        dimension: side,
        child: Stack(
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
                duration: const Duration(milliseconds: 250),
                child: child,
              ),
              errorBuilder: (context, _, _) => ArtPlaceholder(size: side, radius: radius),
            ),
          ],
        ),
      ),
    );
  }
}

class _Halo extends StatelessWidget {
  const _Halo({
    required this.art,
    required this.pulse,
    required this.side,
    required this.url,
    required this.opacity,
  });

  final ValueListenable<CoverArt?> art;
  final ValueListenable<PulseFrame> pulse;
  final double side;
  final String? url;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final d = side * FocusGeo.halo;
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
            Widget image = AnimatedSwitcher(
              duration: FocusGeo.swap,
              switchInCurve: Curves.linear,
              switchOutCurve: const Threshold(0),
              child: glow == null
                  ? const SizedBox.shrink(key: ValueKey('halo-none'))
                  : Opacity(
                      opacity: opacity,
                      child: RawImage(
                        key: ValueKey('halo|${a!.url}'),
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

// A previous or next track behind the cover: always sharp, α 0.85 with a
// 20% black dim, no glow and no caption. A click plays it; Focus stays.
class FocusSide extends StatelessWidget {
  const FocusSide({
    super.key,
    required this.player,
    required this.previous,
    required this.opacity,
  });

  final PlayerController player;
  final bool previous;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: player,
      builder: (context, _) {
        final q = player.queue;
        final i = previous ? q.previousIndex() : q.nextIndex();
        final items = q.items;
        final t = i == null || i == q.index || i >= items.length ? null : items[i];
        final url = FocusGeo.artUrlOf(t);
        Widget card = url == null
            ? const SizedBox.shrink(key: ValueKey('side-none'))
            : MouseRegion(
                key: ValueKey('side|${t!.id}|$url'),
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => player.playAt(i!),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(FocusGeo.radius),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image(
                          image: FocusGeo.provider(url),
                          fit: BoxFit.cover,
                          filterQuality: FilterQuality.medium,
                          errorBuilder: (context, _, _) => const SizedBox.shrink(),
                        ),
                        const ColoredBox(color: FocusGeo.sideDim),
                      ],
                    ),
                  ),
                ),
              );
        card = AnimatedSwitcher(
          duration: FocusGeo.swap,
          switchInCurve: Curves.linear,
          switchOutCurve: const Threshold(0),
          layoutBuilder: (current, previous) => Stack(
            fit: StackFit.expand,
            children: [...previous, ?current],
          ),
          child: card,
        );
        return RepaintBoundary(
          child: Opacity(opacity: FocusGeo.sideAlpha * opacity.clamp(0.0, 1.0), child: card),
        );
      },
    );
  }
}
