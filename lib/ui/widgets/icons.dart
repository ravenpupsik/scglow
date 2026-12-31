import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../theme/tokens.dart';

enum AgGlyph {
  minimize,
  maximize,
  restore,
  close,
  search,
  heart,
  heartOutline,
  play,
  pause,
  prev,
  next,
  shuffle,
  repeat,
  repeatOne,
  volume,
  mute,
  list,
  queue,
  sort,
  cloud,
  grip,
  show,
  refresh,
  repost,
  comment,
  lyrics,
  more,
  logout,
  sun,
  moon,
  pin,
  check,
  chevron,
  note,
  jump,
}

class AgIcon extends StatelessWidget {
  const AgIcon(this.glyph,
      {super.key, required this.color, this.size = 24, this.glossyHeart = false, this.shadow});

  final AgGlyph glyph;
  final Color color;
  final double size;
  final bool glossyHeart;
  final Shadow? shadow;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: CustomPaint(
          size: Size.square(size),
          painter: AgIconPainter(glyph, color, glossyHeart: glossyHeart, shadow: shadow),
        ),
      );
}

class AgIconPainter extends CustomPainter {
  AgIconPainter(this.glyph, this.color, {this.glossyHeart = false, this.shadow});

  final AgGlyph glyph;
  final Color color;
  final bool glossyHeart;
  final Shadow? shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final shadow = this.shadow;
    if (shadow != null) {
      canvas.save();
      canvas.translate(shadow.offset.dx, shadow.offset.dy);
      _paintGlyph(canvas, size, shadow.toPaint());
      canvas.restore();
    }
    _paintGlyph(canvas, size, Paint()..color = color);
  }

  void _paintGlyph(Canvas canvas, Size size, Paint fill) {
    final s = size.width;
    Paint stroke(double w) => Paint()
      ..color = fill.color
      ..maskFilter = fill.maskFilter
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..isAntiAlias = true;
    Offset p(double x, double y) => Offset(s * x, s * y);
    void line(double x0, double y0, double x1, double y1, double w) =>
        canvas.drawLine(p(x0, y0), p(x1, y1), stroke(w));
    void poly(List<Offset> pts) =>
        canvas.drawPath(Path()..addPolygon(pts, true), fill);

    switch (glyph) {
      case AgGlyph.minimize:
        line(0.22, 0.52, 0.78, 0.52, 1.2);
      case AgGlyph.maximize:
        canvas.drawRect(Rect.fromLTRB(s * .26, s * .26, s * .74, s * .74), stroke(1.2));
      case AgGlyph.restore:
        canvas.drawRect(Rect.fromLTRB(s * .26, s * .34, s * .66, s * .74), stroke(1.2));
        canvas.drawPath(
            Path()
              ..moveTo(s * .34, s * .34)
              ..lineTo(s * .34, s * .26)
              ..lineTo(s * .74, s * .26)
              ..lineTo(s * .74, s * .66)
              ..lineTo(s * .66, s * .66),
            stroke(1.2));
      case AgGlyph.close:
        line(0.30, 0.30, 0.70, 0.70, 1.2);
        line(0.70, 0.30, 0.30, 0.70, 1.2);
      case AgGlyph.search:
        canvas.drawOval(Rect.fromLTRB(s * .18, s * .18, s * .62, s * .62), stroke(1.3));
        line(0.58, 0.58, 0.78, 0.78, 1.3);
      case AgGlyph.heart:
        if (glossyHeart) {
          _heartLens(canvas, s);
          break;
        }
        _heart(canvas, s, fill, stroke(1.3), true);
      case AgGlyph.heartOutline:
        _heart(canvas, s, fill, stroke(1.3), false);
      case AgGlyph.play:
        poly([p(.36, .24), p(.36, .76), p(.76, .50)]);
      case AgGlyph.pause:
        final w = s * 0.14;
        canvas.drawRRect(
            RRect.fromLTRBR(s * .28, s * .24, s * .28 + w, s * .76, const Radius.circular(1)),
            fill);
        canvas.drawRRect(
            RRect.fromLTRBR(s * .58, s * .24, s * .58 + w, s * .76, const Radius.circular(1)),
            fill);
      case AgGlyph.prev:
        poly([p(.66, .26), p(.66, .74), p(.32, .50)]);
        canvas.drawRect(Rect.fromLTRB(s * .24, s * .26, s * .32, s * .74), fill);
      case AgGlyph.next:
        poly([p(.34, .26), p(.34, .74), p(.68, .50)]);
        canvas.drawRect(Rect.fromLTRB(s * .68, s * .26, s * .76, s * .74), fill);
      case AgGlyph.shuffle:
        line(.18, .32, .42, .32, 1.3);
        line(.58, .32, .78, .32, 1.3);
        line(.42, .32, .58, .68, 1.3);
        line(.18, .68, .42, .68, 1.3);
        line(.58, .68, .78, .68, 1.3);
        poly([p(.78, .32), p(.66, .24), p(.66, .40)]);
        poly([p(.78, .68), p(.66, .60), p(.66, .76)]);
      case AgGlyph.repeat:
      case AgGlyph.repeatOne:
        canvas.drawPath(
          Path()
            ..moveTo(s * .20, s * .48)
            ..quadraticBezierTo(s * .20, s * .29, s * .39, s * .29)
            ..lineTo(s * .79, s * .29)
            ..moveTo(s * .69, s * .19)
            ..lineTo(s * .79, s * .29)
            ..lineTo(s * .69, s * .39)
            ..moveTo(s * .80, s * .52)
            ..quadraticBezierTo(s * .80, s * .71, s * .61, s * .71)
            ..lineTo(s * .21, s * .71)
            ..moveTo(s * .31, s * .61)
            ..lineTo(s * .21, s * .71)
            ..lineTo(s * .31, s * .81),
          stroke(1.25)..strokeCap = StrokeCap.round,
        );
        if (glyph == AgGlyph.repeatOne) {
          final tp = TextPainter(
            text: TextSpan(
              text: '1',
              style: AgType.ui(8, color, weight: 700).copyWith(height: 1),
            ),
            textDirection: TextDirection.ltr,
          )..layout();
          tp.paint(canvas, p(.50, .54) - Offset(tp.width / 2, tp.height / 2));
        }
      case AgGlyph.volume:
      case AgGlyph.mute:
        poly([p(.22, .38), p(.38, .38), p(.54, .24), p(.54, .76), p(.38, .62), p(.22, .62)]);
        _arc(canvas, Rect.fromLTRB(s * .42, s * .30, s * .78, s * .70), stroke(1.2));
        _arc(canvas, Rect.fromLTRB(s * .50, s * .22, s * .90, s * .78), stroke(1.2));
        if (glyph == AgGlyph.mute) line(.18, .80, .82, .20, 1.4);
      case AgGlyph.list:
        for (final yy in const [.26, .50, .74]) {
          canvas.drawRRect(
              RRect.fromLTRBR(s * .18, s * (yy - .05), s * .32, s * (yy + .05),
                  const Radius.circular(1)),
              fill);
          line(.42, yy, .82, yy, 1.3);
        }
      case AgGlyph.queue:
        for (var i = 0; i < 3; i++) {
          final yy = .26 + i * .22;
          line(.22, yy, .78, yy, 1.3);
        }
      case AgGlyph.sort:
        poly([p(.50, .70), p(.28, .40), p(.72, .40)]);
      case AgGlyph.cloud:
        canvas.drawOval(Rect.fromLTRB(s * .12, s * .38, s * .52, s * .78), fill);
        canvas.drawOval(Rect.fromLTRB(s * .32, s * .22, s * .72, s * .64), fill);
        canvas.drawOval(Rect.fromLTRB(s * .52, s * .40, s * .88, s * .80), fill);
        canvas.drawRRect(
            RRect.fromLTRBR(s * .18, s * .52, s * .82, s * .80, const Radius.circular(2)),
            fill);
      case AgGlyph.grip:
        for (var i = 0; i < 3; i++) {
          for (var j = 0; j < 2; j++) {
            canvas.drawCircle(p(.32 + j * .36, .22 + i * .28), 1.15, fill);
          }
        }
      case AgGlyph.show:
        canvas.drawRect(Rect.fromLTRB(s * .26, s * .26, s * .74, s * .74), stroke(1.2));
        canvas.drawRect(Rect.fromLTRB(s * .26, s * .26, s * .74, s * .42), fill);
      case AgGlyph.repost:
        const deg = math.pi / 180;
        final c = p(.50, .50);
        final r = s * .27;
        for (final start in const [200.0, 20.0]) {
          const sweep = 110.0;
          canvas.drawArc(Rect.fromCircle(center: c, radius: r), start * deg,
              sweep * deg, false, stroke(1.3));
          final e = (start + sweep) * deg;
          final end = c + Offset(math.cos(e), math.sin(e)) * r;
          final ahead = Offset(-math.sin(e), math.cos(e)) * (s * .22);
          final half = Offset(math.cos(e), math.sin(e)) * (s * .15);
          poly([end + ahead, end + half, end - half]);
        }
      case AgGlyph.refresh:
        const deg = math.pi / 180;
        canvas.drawArc(
            Rect.fromCenter(center: p(.50, .50), width: s * .56, height: s * .56),
            55 * deg,
            250 * deg,
            false,
            stroke(1.3));
        poly([p(.74, .18), p(.86, .34), p(.62, .34)]);
      case AgGlyph.comment:
        canvas.drawPath(
            Path()
              ..moveTo(s * .28, s * .20)
              ..lineTo(s * .72, s * .20)
              ..quadraticBezierTo(s * .86, s * .20, s * .86, s * .34)
              ..lineTo(s * .86, s * .52)
              ..quadraticBezierTo(s * .86, s * .66, s * .72, s * .66)
              ..lineTo(s * .48, s * .66)
              ..lineTo(s * .30, s * .82)
              ..lineTo(s * .30, s * .66)
              ..quadraticBezierTo(s * .14, s * .66, s * .14, s * .52)
              ..lineTo(s * .14, s * .34)
              ..quadraticBezierTo(s * .14, s * .20, s * .28, s * .20)
              ..close(),
            stroke(1.3)..strokeJoin = StrokeJoin.round);
      case AgGlyph.lyrics:
        for (final x in const [0.21, 0.56]) {
          poly([
            p(x + .21, .24), p(x + .12, .48), p(x + .25, .48),
            p(x + .25, .75), p(x, .75), p(x, .47), p(x + .11, .24),
          ]);
        }
      case AgGlyph.more:
        for (final dx in const [.28, .50, .72]) {
          canvas.drawCircle(p(dx, .50), s * .06, fill);
        }
      case AgGlyph.logout:
        canvas.drawRRect(
            RRect.fromLTRBR(s * .22, s * .22, s * .58, s * .78, const Radius.circular(1.5)),
            stroke(1.3));
        line(.48, .50, .82, .50, 1.3);
        line(.70, .38, .82, .50, 1.3);
        line(.70, .62, .82, .50, 1.3);
      case AgGlyph.sun:
        final r = s * .16;
        canvas.drawCircle(p(.5, .5), r, stroke(1.3));
        for (var i = 0; i < 8; i++) {
          final a = i * math.pi / 4;
          final d = Offset(math.cos(a), math.sin(a));
          canvas.drawLine(p(.5, .5) + d * (r * 1.6), p(.5, .5) + d * (r * 2.2), stroke(1.2));
        }
      case AgGlyph.moon:
        canvas.drawPath(Path()
          ..moveTo(s * .48, s * .17)
          ..cubicTo(s * .06, s * .21, s * .07, s * .84, s * .52, s * .84)
          ..quadraticBezierTo(s * .74, s * .84, s * .84, s * .62)
          ..quadraticBezierTo(s * .42, s * .64, s * .48, s * .17)
          ..close(), fill);
      case AgGlyph.pin:
        canvas.drawPath(Path()..addPolygon([
          p(.29,.20), p(.71,.20), p(.62,.30), p(.62,.48),
          p(.76,.62), p(.24,.62), p(.38,.48), p(.38,.30),
        ], true), stroke(1.35)..strokeJoin = StrokeJoin.round);
        line(.5,.62,.5,.85,1.35);
      case AgGlyph.check:
        line(.22, .52, .42, .72, 1.6);
        line(.42, .72, .80, .28, 1.6);
      case AgGlyph.chevron:
        line(.38, .30, .62, .50, 1.3);
        line(.38, .70, .62, .50, 1.3);
      case AgGlyph.note:
        canvas.drawOval(Rect.fromLTRB(s * .24, s * .62, s * .48, s * .80), fill);
        canvas.drawRect(Rect.fromLTRB(s * .42, s * .22, s * .48, s * .71), fill);
        canvas.drawPath(
            Path()
              ..moveTo(s * .42, s * .22)
              ..lineTo(s * .74, s * .30)
              ..lineTo(s * .74, s * .42)
              ..lineTo(s * .48, s * .35)
              ..close(),
            fill);
      case AgGlyph.jump:
        _jump(canvas, s, stroke);
    }
  }

  void _jump(Canvas canvas, double s, Paint Function(double) stroke) {
    Offset p(double x, double y) => Offset(s * x, s * y);
    canvas.drawLine(p(.50, .20), p(.50, .62), stroke(1.4));
    canvas.drawPath(
        Path()
          ..moveTo(s * .34, s * .47)
          ..lineTo(s * .50, s * .63)
          ..lineTo(s * .66, s * .47),
        stroke(1.4)
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round);
    canvas.drawLine(p(.26, .78), p(.74, .78), stroke(1.4)..strokeCap = StrokeCap.round);
  }

  void _arc(Canvas canvas, Rect r, Paint paint) {
    const deg = math.pi / 180;
    canvas.drawArc(r, -50 * deg, 100 * deg, false, paint);
  }

  void _heart(Canvas canvas, double s, Paint fill, Paint stroke, bool filled) {
    final pts = [
      Offset(s * .50, s * .82),
      Offset(s * .14, s * .46),
      Offset(s * .14, s * .34),
      Offset(s * .26, s * .20),
      Offset(s * .40, s * .20),
      Offset(s * .50, s * .32),
      Offset(s * .60, s * .20),
      Offset(s * .74, s * .20),
      Offset(s * .86, s * .34),
      Offset(s * .86, s * .46),
    ];
    if (filled) {
      canvas.drawPath(Path()..addPolygon(pts, true), fill);
      canvas.drawOval(Rect.fromLTRB(s * .16, s * .20, s * .52, s * .54), fill);
      canvas.drawOval(Rect.fromLTRB(s * .48, s * .20, s * .84, s * .54), fill);
    } else {
      canvas.drawPath(
          Path()..addPolygon(pts, true), stroke..strokeJoin = StrokeJoin.round);
    }
  }

  void _heartLens(Canvas canvas, double s) {
    final path = Path()
      ..moveTo(s * .50, s * .81)
      ..cubicTo(s * .38, s * .69, s * .14, s * .55, s * .14, s * .37)
      ..cubicTo(s * .14, s * .17, s * .39, s * .14, s * .50, s * .32)
      ..cubicTo(s * .61, s * .14, s * .86, s * .17, s * .86, s * .37)
      ..cubicTo(s * .86, s * .55, s * .62, s * .69, s * .50, s * .81)
      ..close();
    canvas.drawPath(path, Paint()
      ..color = color.withAlpha(118)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5));
    canvas.drawPath(path, Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.45, -0.6),
        radius: 1.05,
        colors: [
          Color.lerp(color, const Color(0xffffffff), .58)!,
          Color.lerp(color, const Color(0xffffffff), .14)!,
          Color.lerp(color, const Color(0xff000000), .32)!,
        ],
        stops: const [0, 0.30, 1],
      ).createShader(path.getBounds()));
    canvas.drawPath(path, Paint()
      ..color = Color.lerp(color, const Color(0xffffffff), .5)!.withAlpha(187)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.65);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(s * .33, s * .29), width: 2.7, height: 1.1),
      Paint()..color = const Color(0xCAFFFFFF),
    );
  }

  @override
  bool shouldRepaint(AgIconPainter old) =>
      old.glyph != glyph || old.color != color ||
      old.glossyHeart != glossyHeart || old.shadow != shadow;
}
