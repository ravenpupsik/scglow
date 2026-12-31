import '../strings.dart';

import 'package:flutter/material.dart';

import '../../app/app_services.dart';
import '../../app/ui_state.dart';
import '../../core/models.dart';
import '../format.dart';
import '../motion.dart';
import '../theme/tokens.dart';
import 'art_image.dart';
import 'icons.dart';
import 'interactive.dart';
import 'track_menu.dart';

class ArtistName extends StatelessWidget {
  const ArtistName({super.key, required this.track, required this.style, this.maxLines = 1});

  final int maxLines;

  final Track track;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final url = track.uploaderUrl;
    if (url==null || url.isEmpty || track.artistName.trim().isEmpty) {
      return Text(track.artistName,
          maxLines: maxLines, overflow: TextOverflow.ellipsis, style: style);
    }
    return _ArtistLink(name: track.artistName, url: url, style: style, maxLines: maxLines);
  }
}

class _ArtistLink extends StatefulWidget {
  const _ArtistLink({
    required this.name,
    required this.maxLines,
    required this.url,
    required this.style,
  });

  final String name;
  final int maxLines;
  final String? url;
  final TextStyle style;

  @override
  State<_ArtistLink> createState() => _ArtistLinkState();
}

class _ArtistLinkState extends State<_ArtistLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final style = widget.style.copyWith(
      decoration: _hover ? TextDecoration.underline : TextDecoration.none,
      decorationColor: widget.style.color,
    );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          final app=AppScope.of(context);
          app.focus.exit();
          app.panel.close();
          app.nav.go(BrowseRoute(Destination.artist,name:widget.name,url:widget.url));
        },
        child: Text(widget.name,
            maxLines: widget.maxLines, overflow: TextOverflow.ellipsis, style: style),
      ),
    );
  }
}

abstract final class RowGeo {
  static const hoverInset = 6.0;
  static const lineInset = 16.0;
  static const lead = 10.0;
  static const handle = 18.0;
  static const right = 16.0;
  static const coverGap = 10.0;
  static const fillRadius = 4.0;
  static const edgeRadius = 8.0;

  static const durCol = 26.0;

  static double cover({bool handle = false}) =>
      lead + (handle ? RowGeo.handle : 0) + Dp.dotCol;
}

class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.track,
    this.playing = false,
    this.liked = false,
    this.unavailable,
    this.preview = false,
    this.showLine = true,
    this.edge = false,
    this.handle,
    this.onTap,
    this.onLike,
    this.onRemove,
    this.forceHover = false,
    this.libraryStyle = false,
    this.selected = false,
    this.selecting = false,
  });

  final Track track;
  final bool playing;
  final bool liked;
  final Unavailable? unavailable;
  final bool preview;
  final bool showLine;

  final bool edge;

  final Widget? handle;
  final VoidCallback? onTap;
  final VoidCallback? onLike;
  final VoidCallback? onRemove;
  final bool forceHover;
  final bool libraryStyle;
  final bool selected,selecting;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    final blocked = unavailable != null;
    return TrackMenuRow(
      track: track,
      inset: RowGeo.hoverInset,
      builder: (openMenu) => Interactive(
        onTap: onTap,
        onDoubleClick: onTap == null || blocked || selecting ? null : () => openFocusFor(context, track),
        onSecondaryTap: openMenu,
        builder: (context, s) {
          final hovered = s.hovered || s.focused || forceHover;
          Color? fill;
          if (selected) {
            fill = c.accent.withValues(alpha:.16);
          } else if (s.pressed && !blocked) {
            fill = c.pressed;
          } else if (playing) {
            fill = libraryStyle
                ? Color.alphaBlend(c.accent.withValues(alpha: 0.12), c.playingFill)
                : c.playingFill;
          } else if (hovered && !blocked) {
            fill = c.hover;
          }
          return CustomPaint(
            painter: RowBackground(
              fill: fill,
              radius: edge || libraryStyle ? RowGeo.edgeRadius : RowGeo.fillRadius,
              line: showLine ? c.hairline : null,
              focus: s.focused ? c.focus : null,
              lineInset: libraryStyle
                  ? RowGeo.cover(handle: handle != null) + Dp.libraryCover + RowGeo.coverGap
                  : RowGeo.lineInset,
              selection: libraryStyle && playing ? c.accent.withValues(alpha: 0.24) : null,
            ),
            child: SizedBox(
              height: libraryStyle ? Dp.libraryRow : Dp.row,
              child: _content(context, c, blocked, hovered),
            ),
          );
        },
      ),
    );
  }

  Widget _content(BuildContext context, AgColors c, bool blocked, bool hovered) {
    final ink = blocked ? c.disabled : c.ink;
    final artist = blocked ? c.disabled : c.artist;
    final showHeart = liked || hovered;
    final time = preview ? '0:30' : formatMs(track.durationMs);
    final label = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: RowGeo.durCol),
      child: Text(
        blocked
            ? context.tr('Unavailable')
            : time,
        textAlign: TextAlign.right,
        style: AgType.ui(12, blocked ? c.disabled : c.ink2, weight: 500),
      ),
    );
    final heart = SizedBox(
      width: libraryStyle ? 26 : 16,
      height: libraryStyle ? 26 : 16,
      child: showHeart || onLike != null
          ? HeartButton(
              revealOnFocus: !showHeart,
              liked: liked,
              size: libraryStyle ? 26 : 16,
              glyphSize: 22,
              onTap: onLike,
              color: liked
                  ? ((hovered || libraryStyle && playing) && !blocked
                      ? c.accent : c.heartRest)
                  : c.ink2,
            )
          : null,
    );
    return Row(
      children: [
        const SizedBox(width: RowGeo.lead),
        if (handle != null) SizedBox(width: RowGeo.handle, child: handle),
        SizedBox(
          width: Dp.dotCol,
          child: selecting ? Icon(selected?Icons.check_circle:Icons.circle_outlined,size:13,color:selected?c.accent:c.muted) : playing ? Center(child: PlayingDot(color: c.accent)) : null,
        ),
        ArtImage(
            url: track.artworkUrl,
            size: libraryStyle ? Dp.libraryCover : Dp.rowCover,
            dimmed: blocked,
            radius: Dp.rRowCover),
        const SizedBox(width: RowGeo.coverGap),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AgType.ui(13, ink, weight: libraryStyle ? 600 : 550)),
              const SizedBox(height: 2),
              ArtistName(track: track, style: AgType.ui(12, artist)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        if (libraryStyle) ...[
          SizedBox(
            width: 72,
            child: Align(
              alignment: Alignment.centerRight,
              child: blocked
                  ? HoverTip(
                      show: hovered,
                      text: unavailable!.label,
                      child: Text(context.tr('Unavailable'), style: AgType.ui(10, c.disabled)),
                    )
                  : preview ? const PreviewBadge(quiet: true) : null,
            ),
          ),
          const SizedBox(width: 5),
          heart,
          SizedBox(
            width: 56,
            child: Text(
              blocked ? '—' : time,
              textAlign: TextAlign.right,
              style: AgType.tnum(12, blocked ? c.disabled : c.ink2, weight: 500),
              maxLines: 1,
            ),
          ),
        ] else ...[
          heart,
          const SizedBox(width: 8),
          if (preview && !blocked) ...[
            const PreviewBadge(),
            const SizedBox(width: 8),
          ],
          if (blocked)
            HoverTip(show: hovered, text: unavailable!.label, child: label)
          else
            label,
        ],
        if (onRemove != null) ...[
          const SizedBox(width: 10),
          Tooltip(
            message: context.tr('Remove from queue'),
            child: IconButton(
              icon: const Icon(Icons.close_rounded, size: 16),
              color: hovered ? c.ink : c.muted,
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints.tightFor(width: 28, height: 28),
              padding: EdgeInsets.zero,
              onPressed: onRemove,
            ),
          ),
        ],
        const SizedBox(width: RowGeo.right),
      ],
    );
  }
}

class PlayingDot extends StatelessWidget {
  const PlayingDot({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}

class RowBackground extends CustomPainter {
  RowBackground({
    this.fill, this.line, this.focus, this.radius = 0,
    this.lineInset = RowGeo.lineInset, this.selection,
  });

  final Color? fill, line, focus;
  final double radius;
  final double lineInset;
  final Color? selection;

  @override
  void paint(Canvas canvas, Size size) {
    final box = Rect.fromLTRB(
        RowGeo.hoverInset, 0, size.width - RowGeo.hoverInset, size.height);
    if (fill != null) {
      canvas.drawRRect(RRect.fromRectAndRadius(box, Radius.circular(radius)),
          Paint()..color = fill!);
    }
    if (line != null) {
      canvas.drawRect(
          Rect.fromLTRB(lineInset, size.height - 1,
              size.width - RowGeo.lineInset, size.height),
          Paint()..color = line!);
    }
    if (selection != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(box.deflate(0.5), Radius.circular(radius)),
        Paint()
          ..color = selection!
          ..style = PaintingStyle.stroke,
      );
    }
    if (focus != null) {
      const o = 2 + Dp.focus / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(box.deflate(o), const Radius.circular(6)),
        Paint()
          ..color = focus!
          ..style = PaintingStyle.stroke
          ..strokeWidth = Dp.focus,
      );
    }
  }

  @override
  bool shouldRepaint(RowBackground old) =>
      old.fill != fill || old.line != line || old.focus != focus ||
      old.radius != radius || old.lineInset != lineInset || old.selection != selection;
}

class PreviewBadge extends StatelessWidget {
  const PreviewBadge({super.key, this.quiet = false});

  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return Container(
      height: 18,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: quiet ? c.glassTile : null,
        border: Border.all(color: quiet ? c.rim : c.ink2, width: 1),
        borderRadius: BorderRadius.circular(quiet ? 6 : Dp.rBadge),
      ),
      child: Center(
        widthFactor: 1,
        child: Text(context.tr('Preview'), style: AgType.ui(10, c.ink2, weight: 650)),
      ),
    );
  }
}

class HeartButton extends StatelessWidget {
  const HeartButton({
    super.key,
    required this.liked,
    required this.onTap,
    this.size = 16,
    this.color,
    this.glyphSize,
    this.glossy = false,
    this.revealOnFocus = false,
  });

  final bool liked;
  final VoidCallback? onTap;
  final double size;
  final Color? color;

  final double? glyphSize;
  final bool glossy;
  final bool revealOnFocus;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return Interactive(
      semanticLabel: liked ? 'Remove from Likes' : 'Add to Likes',
      onTap: onTap,
      builder: (context, state) => revealOnFocus && !state.focused && !state.hovered
          ? SizedBox.square(dimension: size)
          : FocusRing(
        show: state.focused,
        radius: size / 2,
        child: SizedBox.square(
          dimension: size,
          child: OverflowBox(
            minWidth: 0,
            minHeight: 0,
            maxWidth: glyphSize ?? size,
            maxHeight: glyphSize ?? size,
            child: AgIcon(
              liked ? AgGlyph.heart : AgGlyph.heartOutline,
              color: color ?? (liked ? c.accent : c.ink2),
              size: glyphSize ?? size,
              glossyHeart: glossy && liked,
            ),
          ),
        ),
      ),
    );
  }
}

class HoverTip extends StatefulWidget {
  const HoverTip({
    super.key,
    required this.show,
    required this.text,
    required this.child,
  });

  final bool show;
  final String text;
  final Widget child;

  @override
  State<HoverTip> createState() => _HoverTipState();
}

class _HoverTipState extends State<HoverTip> {
  final _link = LayerLink();
  final _portal = OverlayPortalController();

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(HoverTip old) {
    super.didUpdateWidget(old);
    if (old.show != widget.show) _sync();
  }

  void _sync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.show && !_portal.isShowing) _portal.show();
      if (!widget.show && _portal.isShowing) _portal.hide();
    });
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _link,
      child: OverlayPortal(
        controller: _portal,
        overlayChildBuilder: (context) => Positioned(
          left: 0,
          top: 0,
          child: CompositedTransformFollower(
            link: _link,
            targetAnchor: Alignment.topRight,
            followerAnchor: Alignment.bottomRight,
            offset: const Offset(4, -10),
            child: IgnorePointer(child: TipBox(text: widget.text)),
          ),
        ),
        child: widget.child,
      ),
    );
  }
}

class TipBox extends StatelessWidget {
  const TipBox({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    final fill = c.tipFill;
    return CustomPaint(
      painter: _CaretPainter(fill),
      child: Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          border: Border.all(color: Color.alphaBlend(c.rim, c.bg)),
          borderRadius: BorderRadius.circular(Dp.rTooltip),
        ),
        child: Text(context.tr(text), style: AgType.ui(11, c.ink, weight: 500)),
      ),
    );
  }
}

class _CaretPainter extends CustomPainter {
  _CaretPainter(this.fill);

  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width - 14;
    final y = size.height - 1;
    canvas.drawPath(
      Path()
        ..moveTo(x - 5, y)
        ..lineTo(x, y + 6)
        ..lineTo(x + 5, y)
        ..close(),
      Paint()..color = fill,
    );
  }

  @override
  bool shouldRepaint(_CaretPainter old) => old.fill != fill;
}

class SkeletonRows extends StatefulWidget {
  const SkeletonRows({super.key, this.count = 3, this.opacity, this.libraryStyle = false});

  final int count;

  final double? opacity;
  final bool libraryStyle;

  @override
  State<SkeletonRows> createState() => _SkeletonRowsState();
}

class _SkeletonRowsState extends State<SkeletonRows>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );
  late final Animation<double> _a = Tween(begin: 1.0, end: 0.55)
      .chain(CurveTween(curve: Curves.easeInOut))
      .animate(_c);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void didUpdateWidget(SkeletonRows oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.opacity != widget.opacity) _syncPulse();
  }

  void _syncPulse() {
    if (widget.opacity == null && !MotionScope.reduced(context)) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c.reset();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    final f = widget.opacity;
    final height = widget.libraryStyle ? Dp.libraryRow : Dp.row;
    final cover = widget.libraryStyle ? Dp.libraryCover : Dp.rowCover;
    return Column(
      children: [
        for (var j = 0; j < widget.count; j++)
          SizedBox(
            height: height,
            child: CustomPaint(
              painter: RowBackground(
                  line: j < widget.count - 1 ? c.hairline : null),
              child: f != null
                  ? CustomPaint(
                      painter: _SkeletonPainter(
                          c.skeleton.withValues(alpha: c.skeleton.a * f), cover),
                      size: Size(double.infinity, height),
                    )
                  : FadeTransition(
                      opacity: _a,
                      child: CustomPaint(
                        painter: _SkeletonPainter(c.skeleton, cover),
                        size: Size(double.infinity, height),
                      ),
                    ),
            ),
          ),
      ],
    );
  }
}

class _SkeletonPainter extends CustomPainter {
  _SkeletonPainter(this.color, this.cover);

  final Color color;
  final double cover;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    final x = RowGeo.cover();
    final right = size.width - RowGeo.right;
    void rr(Rect r, double radius) =>
        canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)), p);
    rr(Rect.fromLTWH(x, (size.height - cover) / 2, cover, cover),
        Dp.rRowCover);
    rr(Rect.fromLTRB(x + 42, 12, x + 216, 21), 3);
    rr(Rect.fromLTRB(x + 42, 26, x + 136, 34), 3);
    rr(Rect.fromLTRB(right - 32, 16, right, 28), 3);
  }

  @override
  bool shouldRepaint(_SkeletonPainter old) => old.color != color || old.cover != cover;
}
