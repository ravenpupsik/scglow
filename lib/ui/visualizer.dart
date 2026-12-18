import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/app_services.dart';
import '../platform/desktop_lyrics.dart';
import 'cover_scene.dart';
import 'motion.dart';
import 'theme/tokens.dart';

/// A rolling envelope, not frequency bins. The timer exists only in Focus.
class GlowVisualizer extends StatefulWidget {
  const GlowVisualizer({super.key, required this.cover});
  final Rect cover;
  @override
  State<GlowVisualizer> createState() => _GlowVisualizerState();
}

class _GlowVisualizerState extends State<GlowVisualizer> {
  final samples = ValueNotifier<List<double>>(List.filled(64, 0));
  Timer? timer;
  bool busy = false;
  int? id;
  late AppServices app;
  CoverScene? scene;
  bool reduced = false;
  bool connected = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (connected) _disconnect();
    connected = true;
    app = AppScope.of(context);
    scene = CoverSceneScope.maybeOf(context);
    reduced =
        MotionScope.reduced(context) || !TickerMode.valuesOf(context).enabled;
    app.player.addListener(_sync);
    app.window.active.addListener(_sync);
    _sync();
  }

  void _sync() {
    final current = app.player.current?.id;
    if (id != current) {
      id = current;
      samples.value = List.filled(64, 0);
    }
    if (!reduced &&
        app.player.playing &&
        app.window.active.value &&
        current != null) {
      timer ??= Timer.periodic(const Duration(milliseconds: 40), _tick);
    } else {
      timer?.cancel();
      timer = null;
    }
  }

  Future<void> _tick(Timer source) async {
    if (busy) return;
    busy = true;
    final track = id;
    double value = -1;
    try {
      value = await glowChannel.invokeMethod<double>('peak') ?? -1;
    } catch (_) {
      // The SoundCloud envelope can also drive the display without a meter.
    } finally {
      busy = false;
    }
    if (!mounted || source != timer || track != id) return;
    if (value < 0) {
      final wave = scene?.wave.value;
      final total = app.player.duration.value.inMilliseconds;
      if (wave == null || wave.isEmpty || total <= 0) return;
      final fraction = app.player.position.value.inMilliseconds / total;
      value = wave[(wave.length * fraction).floor().clamp(0, wave.length - 1)];
    }
    final previous = samples.value;
    final next = math.max(
      math.sqrt(value.clamp(0.0, 1.0)),
      previous.last * .83,
    );
    if (next == 0 && previous.every((s) => s == 0)) return;
    samples.value = [...previous.skip(1), next];
  }

  void _disconnect() {
    timer?.cancel();
    timer = null;
    app.player.removeListener(_sync);
    app.window.active.removeListener(_sync);
  }

  @override
  void dispose() {
    _disconnect();
    samples.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AgColors.of(context);
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: EnvelopePainter(
            samples,
            widget.cover,
            app.studio['visual'],
            app.studio['vizHeight'] / 100,
            c.accent,
            c.ink,
          ),
        ),
      ),
    );
  }
}

class EnvelopePainter extends CustomPainter {
  EnvelopePainter(
    this.samples,
    this.cover,
    this.mode,
    this.gain,
    this.color,
    this.ink,
  ) : super(repaint: samples);
  final ValueNotifier<List<double>> samples;
  final Rect cover;
  final int mode;
  final double gain;
  final Color color, ink;
  @override
  void paint(Canvas canvas, Size size) {
    final data = samples.value;
    final center = cover.center;
    final radius = cover.width * .54;
    final width = math.min(size.width * .93, cover.width * 2.4);
    final brush = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = (width / 270).clamp(1.4, 4.0);
    for (var i = 0; i < data.length; i++) {
      final f = i / data.length;
      final amp = data[i] * gain;
      brush.color = Color.lerp(
        color,
        ink,
        .45 * f,
      )!.withValues(alpha: .14 + .46 * f);
      for (final sign in const [-1, 1]) {
        if (mode == 2) {
          final a = (f - .5) * math.pi;
          final d = Offset(sign * math.cos(a), math.sin(a));
          canvas.drawLine(
            center + d * radius,
            center + d * (radius + 2 + amp * radius * .33),
            brush,
          );
        } else {
          final dx = center.dx + sign * (1 - f) * width / 2;
          final dy = cover.bottom + math.min(26.0, cover.height * .15);
          final h = 1 + amp * math.min(16.0, cover.height * .085);
          canvas.drawLine(Offset(dx, dy - h), Offset(dx, dy + h), brush);
        }
      }
    }
  }

  @override
  bool shouldRepaint(EnvelopePainter old) =>
      cover != old.cover ||
      mode != old.mode ||
      gain != old.gain ||
      color != old.color ||
      ink != old.ink ||
      samples != old.samples;
}
