import '../strings.dart';
import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../motion.dart';
import 'icons.dart';
import 'interactive.dart';

BoxDecoration glassButton(
  AgColors c,
  InteractState state, {
  required double radius,
  bool primary = false,
  bool enabled = true,
  Color? tint,
}) {
  final fill = tint ?? (primary ? c.ink : c.glassTile);
  final gleam = Colors.white.withValues(
    alpha: state.pressed ? 0.06 : (state.hovered ? 0.34 : 0.23),
  );
  Color shade(Color light) => enabled ? light : light.withValues(alpha: light.a * 0.55);
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        shade(Color.alphaBlend(gleam, fill)),
        shade(fill),
        shade(Color.alphaBlend(
          Colors.black.withValues(alpha: state.pressed ? 0.19 : 0.09),
          fill,
        )),
      ],
      stops: const [0, 0.48, 1],
    ),
    border: Border.all(
      color: shade(Color.alphaBlend(
        Colors.white.withValues(alpha: c.isNight ? 0.20 : 0.55),
        c.rim,
      )),
    ),
    boxShadow: state.pressed || !enabled
        ? null
        : [
            BoxShadow(
              color: c.pillShadow.withValues(alpha: c.isNight ? 0.20 : 0.12),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
  );
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.width,
    this.height = 36,
    this.fontSize = 13,
    this.glyph,
  });

  final String label;
  final VoidCallback? onTap;
  final double? width;
  final double height;
  final double fontSize;

  final AgGlyph? glyph;

  double get _radius => height / 2;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return Interactive(
      onTap: onTap,
      builder: (context, s) => FocusRing(
        show: s.focused,
        radius: _radius,
        child: Container(
          width: width,
          height: height,
          padding: width == null
              ? EdgeInsets.only(
                  left: glyph != null ? (height <= Dp.libraryControlH ? 7 : 18) : 24,
                  right: height <= Dp.libraryControlH ? 12 : 24)
              : EdgeInsets.zero,
          alignment: Alignment.center,
          decoration: glassButton(c, s,
              radius: _radius, primary: true, enabled: onTap != null),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (glyph != null) ...[
                AgIcon(glyph!, color: c.bg, size: fontSize + 6),
                const SizedBox(width: 2),
              ],
              Flexible(
                child: Text(context.tr(label),
                    style: AgType.ui(fontSize, c.bg, weight: 600),
                    maxLines: 1,
                    overflow: TextOverflow.fade,
                    softWrap: false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.width,
    this.height = 36,
    this.fontSize = 13,
    this.weight = 600,
    this.hPad = 10,
    this.glyph,
  });

  const SecondaryButton.small({
    super.key,
    required this.label,
    required this.onTap,
    this.height = 24,
  })  : width = null,
        fontSize = 11,
        weight = 650,
        hPad = 10,
        glyph = null;

  final String label;
  final VoidCallback? onTap;
  final double? width;
  final double height;
  final double fontSize;
  final int weight;
  final double hPad;
  final AgGlyph? glyph;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    final radius = height / 2;
    return Interactive(
      onTap: onTap,
      builder: (context, s) => FocusRing(
        show: s.focused,
        radius: radius,
        child: Container(
          width: width,
          height: height,
          padding: width == null
              ? EdgeInsets.symmetric(horizontal: hPad)
              : EdgeInsets.zero,
          alignment: Alignment.center,
          decoration: glassButton(c, s, radius: radius, enabled: onTap != null),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (glyph != null) ...[
                AgIcon(glyph!, color: onTap == null ? c.disabled : c.ink2, size: 17),
                const SizedBox(width: 5),
              ],
              Flexible(child: Text(context.tr(label),
                  style: AgType.ui(fontSize, onTap == null ? c.disabled : c.ink,
                      weight: weight),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
      ),
    );
  }
}

class PlayAllChip extends StatelessWidget {
  const PlayAllChip({
    super.key, required this.onTap, this.label = 'Play all', this.height = Dp.chipH,
  });

  final VoidCallback? onTap;
  final String label;
  final double height;

  @override
  Widget build(BuildContext context) => PrimaryButton(
        label: label,
        onTap: onTap,
        height: height,
        fontSize: 12,
        glyph: AgGlyph.play,
      );
}

class GlassChip extends StatelessWidget {
  const GlassChip({
    super.key, required this.label, required this.onTap, this.width,
    this.height = Dp.chipH, this.glyph,
  });

  final String label;
  final VoidCallback? onTap;
  final double? width;
  final double height;
  final AgGlyph? glyph;

  @override
  Widget build(BuildContext context) => SecondaryButton(
        label: label,
        onTap: onTap,
        width: width,
        height: height,
        glyph: glyph,
        fontSize: 12,
        weight: 500,
        hPad: 10,
      );
}

class IconBtn extends StatelessWidget {
  const IconBtn({
    super.key,
    required this.glyph,
    required this.color,
    required this.onTap,
    this.size = Dp.iconBtn,
    this.iconSize = 24,
    this.semanticLabel,
    this.tile = false,
  });

  final AgGlyph glyph;
  final Color color;
  final VoidCallback? onTap;
  final double size;
  final double iconSize;
  final String? semanticLabel;
  final bool tile;

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    final radius = tile ? size / 2 : Dp.rIconBtn;
    return Interactive(
      onTap: onTap,
      semanticLabel: semanticLabel,
      builder: (context, s) => FocusRing(
        show: s.focused,
        radius: radius,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: tile
              ? glassButton(c, s, radius: radius, enabled: onTap != null)
              : hoverOverlay(c)(s),
          child: AgIcon(glyph, color: color, size: iconSize),
        ),
      ),
    );
  }

  static BoxDecoration? Function(InteractState) hoverOverlay(AgColors c) =>
      (s) => s.pressed || s.hovered
          ? BoxDecoration(
              color: s.pressed ? c.pressed : c.hover,
              borderRadius: BorderRadius.circular(Dp.rIconBtn),
            )
          : null;
}

class RefreshButton extends StatefulWidget {
  const RefreshButton({
    super.key,
    required this.refreshing,
    required this.onTap,
    this.size = Dp.pageIconBtn,
  });

  final bool refreshing;
  final VoidCallback onTap;
  final double size;

  @override
  State<RefreshButton> createState() => _RefreshButtonState();
}

class _RefreshButtonState extends State<RefreshButton>
    with SingleTickerProviderStateMixin {
  late final _spin = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(RefreshButton old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.refreshing && !MotionScope.reduced(context)) {
      if (!_spin.isAnimating) _spin.repeat();
    } else if (_spin.isAnimating) {
      _spin.reset();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    final busy = widget.refreshing;
    return Interactive(
      onTap: busy ? null : widget.onTap,
      cursor: busy ? MouseCursor.defer : SystemMouseCursors.click,
      semanticLabel: 'Refresh',
      builder: (context, s) => FocusRing(
        show: s.focused,
        radius: widget.size / 2,
        child: Container(
          width: widget.size,
          height: widget.size,
          alignment: Alignment.center,
          decoration: glassButton(c, s, radius: widget.size / 2),
          child: RotationTransition(
            turns: _spin,
            child: AgIcon(AgGlyph.refresh,
                color: busy ? c.muted : c.ink2, size: 20),
          ),
        ),
      ),
    );
  }
}
