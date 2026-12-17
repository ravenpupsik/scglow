import 'package:flutter/material.dart';

import 'theme/tokens.dart';

class PlayerGlassPainter extends CustomPainter {
  const PlayerGlassPainter({
    required this.night,
    required this.playCenter,
    required this.hasTrack,
    this.coverTint,
  });

  final bool night;
  final Offset playCenter;
  final bool hasTrack;
  final Color? coverTint;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      bounds,
      const Radius.circular(Dp.rPlayer),
    );
    final height = size.height;
    final width = size.width;
    final base = night ? const Color(0xF0121419) : const Color(0xADFFFFFF);
    final topLight = night ? const Color(0x20FFFFFF) : const Color(0xC7FFFFFF);
    final bottomShade = night
        ? const Color(0x51000000)
        : const Color(0x140A1830);

    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(bounds, Paint()..color = base);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            topLight,
            topLight.withValues(alpha: topLight.a * 0.22),
            Colors.transparent,
            Colors.transparent,
            bottomShade,
          ],
          stops: [0, 5 / height, 16 / height, 1 - 14 / height, 1],
        ).createShader(bounds),
    );
    if (hasTrack) {
      canvas.drawRect(
        bounds,
        Paint()
          ..shader =
              RadialGradient(
                colors: [
                  const Color(0xFFFF2D20)
                      .withValues(alpha: night ? 0.11 : 0.08),
                  Colors.transparent,
                ],
              ).createShader(
                Rect.fromCircle(center: Offset(width / 2, height - 47), radius: 108),
              ),
      );
    }
    canvas.restore();

    Color tint(Color color) {
      final accent = coverTint;
      return accent == null
          ? color
          : Color.lerp(color, accent.withValues(alpha: color.a), 0.13)!;
    }

    final rim = shape.deflate(0.65);
    if (!night) {
      canvas.drawRRect(
        shape.deflate(0.4),
        Paint()
          ..color = const Color(0x290E1522)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8,
      );
    }
    canvas.drawRRect(
      rim,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.25
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            tint(night ? const Color(0x77FFFFFF) : const Color(0xE6FFFFFF)),
            tint(night ? const Color(0x24FFFFFF) : const Color(0x63FFFFFF)),
            tint(night ? const Color(0x4DC7E6FF) : const Color(0x9AFFFFFF)),
          ],
          stops: const [0, 0.48, 1],
        ).createShader(bounds),
    );
    final glints = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;
    for (final (x, color) in [
      (17.0, const Color(0xFFD8F1FF)),
      (width - 17, const Color(0xFFFFE8D9)),
    ]) {
      glints.shader = RadialGradient(
        colors: [
          tint(color.withValues(alpha: night ? 0.54 : 0.68)),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: Offset(x, 12), radius: 37));
      canvas.drawRRect(rim, glints);
    }
    if (hasTrack) {
      glints.shader =
          RadialGradient(
            colors: [
              const Color(0xFFFF8070).withValues(alpha: night ? 0.14 : 0.12),
              Colors.transparent,
            ],
          ).createShader(
            Rect.fromCircle(center: playCenter, radius: 100),
          );
      canvas.drawRRect(rim, glints);
    }
  }

  @override
  bool shouldRepaint(PlayerGlassPainter old) =>
      old.night != night ||
      old.playCenter != playCenter ||
      old.hasTrack != hasTrack ||
      old.coverTint != coverTint;
}
