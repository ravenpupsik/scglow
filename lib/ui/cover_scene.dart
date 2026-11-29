import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../app/app_services.dart';
import '../core/diag_log.dart';
import '../core/models.dart';
import '../player/player_controller.dart';
import 'focus_view.dart';
import 'theme/tokens.dart';
import 'widgets/art_image.dart';
import 'widgets/glass.dart';

abstract final class CoverColor {
  static const satCap = 0.28;
  static const darkL = (11.0, 35.0);
  static const lightL = (80.0, 94.0);
  static const chromaCap = 22.0;

  static Color? dominant(Uint8List rgba, int size) {
    if (size < 16 || rgba.length < size * size * 4) return null;
    final block = size ~/ 16;
    final cells = <List<double>>[];
    for (var by = 0; by < 16; by++) {
      for (var bx = 0; bx < 16; bx++) {
        double r = 0, g = 0, b = 0;
        for (var y = by * block; y < (by + 1) * block; y++) {
          for (var x = bx * block; x < (bx + 1) * block; x++) {
            final i = (y * size + x) * 4;
            r += rgba[i];
            g += rgba[i + 1];
            b += rgba[i + 2];
          }
        }
        final n = (block * block).toDouble();
        cells.add([r / n, g / n, b / n]);
      }
    }
    final mid = cells.where((c) {
      final l = 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2];
      return l > 18 && l < 240;
    }).toList();
    final use = mid.length >= 8 ? mid : cells;
    double r = 0, g = 0, b = 0;
    for (final c in use) {
      r += c[0];
      g += c[1];
      b += c[2];
    }
    final n = use.length;
    return Color.fromARGB(255, (r / n).round(), (g / n).round(), (b / n).round());
  }

  static Color windowTint(Color cover, {required bool night}) {
    final (h, s0, l0) = _rgbToHsl(_rgb(cover));
    final (sl, a0, b0) = _rgbToLab(_hslToRgb(h, math.min(s0, satCap), l0));
    final (lo, hi) = night ? darkL : lightL;
    var l = night
        ? lo + (hi - lo) * (0.25 + 0.55 * ((sl - 10) / 70).clamp(0.0, 1.0))
        : lo + (hi - lo) * (0.35 + 0.55 * ((sl - 10) / 80).clamp(0.0, 1.0));
    l = l.clamp(lo, hi);
    var a = a0, b = b0;
    final c = math.sqrt(a * a + b * b);
    if (c > chromaCap) {
      a *= chromaCap / c;
      b *= chromaCap / c;
    }
    var out = _labToRgb(l, a, b);
    for (var i = 0; i < 16; i++) {
      if (_rgbToHsl(out).$2 <= satCap) break;
      final mean = (out.$1 + out.$2 + out.$3) / 3;
      int mix(int v) => (v * 0.85 + mean * 0.15).round();
      out = (mix(out.$1), mix(out.$2), mix(out.$3));
    }
    return Color.fromARGB(255, out.$1, out.$2, out.$3);
  }

  static (int, int, int) _rgb(Color c) =>
      ((c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round());

  static (double, double, double) _rgbToHsl((int, int, int) c) {
    final r = c.$1 / 255, g = c.$2 / 255, b = c.$3 / 255;
    final mx = math.max(r, math.max(g, b)), mn = math.min(r, math.min(g, b));
    final l = (mx + mn) / 2;
    if (mx == mn) return (0, 0, l);
    final d = mx - mn;
    final s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn);
    double h;
    if (mx == r) {
      h = ((g - b) / d + (g < b ? 6 : 0)) / 6;
    } else if (mx == g) {
      h = ((b - r) / d + 2) / 6;
    } else {
      h = ((r - g) / d + 4) / 6;
    }
    return (h, s, l);
  }

  static (int, int, int) _hslToRgb(double h, double s, double l) {
    if (s == 0) {
      final v = (l * 255).round();
      return (v, v, v);
    }
    double hue(double p, double q, double t) {
      if (t < 0) t += 1;
      if (t > 1) t -= 1;
      if (t < 1 / 6) return p + (q - p) * 6 * t;
      if (t < 1 / 2) return q;
      if (t < 2 / 3) return p + (q - p) * (2 / 3 - t) * 6;
      return p;
    }

    final q = l < 0.5 ? l * (1 + s) : l + s - l * s;
    final p = 2 * l - q;
    return (
      (hue(p, q, h + 1 / 3) * 255).round(),
      (hue(p, q, h) * 255).round(),
      (hue(p, q, h - 1 / 3) * 255).round(),
    );
  }

  static const _wx = 0.95047, _wz = 1.08883;

  static (double, double, double) _rgbToLab((int, int, int) c) {
    double lin(int v) {
      final x = v / 255;
      return x <= 0.04045 ? x / 12.92 : math.pow((x + 0.055) / 1.055, 2.4).toDouble();
    }

    final r = lin(c.$1), g = lin(c.$2), b = lin(c.$3);
    final x = r * 0.4124564 + g * 0.3575761 + b * 0.1804375;
    final y = r * 0.2126729 + g * 0.7151522 + b * 0.0721750;
    final z = r * 0.0193339 + g * 0.1191920 + b * 0.9503041;
    double f(double t) => t > 0.008856 ? math.pow(t, 1 / 3).toDouble() : 7.787 * t + 16 / 116;
    final fx = f(x / _wx), fy = f(y), fz = f(z / _wz);
    return (116 * fy - 16, 500 * (fx - fy), 200 * (fy - fz));
  }

  static (int, int, int) _labToRgb(double l, double a, double b) {
    final fy = (l + 16) / 116, fx = fy + a / 500, fz = fy - b / 200;
    double inv(double t) {
      final t3 = t * t * t;
      return t3 > 0.008856 ? t3 : (t - 16 / 116) / 7.787;
    }

    final x = inv(fx) * _wx, y = inv(fy), z = inv(fz) * _wz;
    int enc(double c) {
      final v = c <= 0.0031308 ? 12.92 * c : 1.055 * math.pow(c, 1 / 2.4) - 0.055;
      return (v.clamp(0.0, 1.0) * 255).round();
    }

    return (
      enc(x * 3.2404542 + y * -1.5371385 + z * -0.4985314),
      enc(x * -0.9692660 + y * 1.8760108 + z * 0.0415560),
      enc(x * 0.0556434 + y * -0.2040259 + z * 1.0572252),
    );
  }
}

class CoverArt {
  const CoverArt({
    required this.url,
    required this.spot,
    required this.bright,
    required this.glow,
    this.dominant,
  });

  final String url;

  final ui.Image spot, bright;

  // 64 px, r=12 blur, S×1.20 V×1.15, radial alpha 0.55 — Focus glow.
  final ui.Image glow;
  final Color? dominant;

  static const source = 64;

  static const sigma = 4.0;
  static const out = 256;
  static const brightGain = 1.08;

  static Uint8List blur(Uint8List rgba, int size, {double sigma = sigma}) {
    final r = (sigma * 3).ceil();
    final k = List<double>.generate(
      2 * r + 1,
      (i) => math.exp(-((i - r) * (i - r)) / (2 * sigma * sigma)),
    );
    final sum = k.reduce((a, b) => a + b);
    for (var i = 0; i < k.length; i++) {
      k[i] /= sum;
    }
    final n = size * size;
    final tmp = Float64List(n * 3), res = Float64List(n * 3);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        double a = 0, b = 0, c = 0;
        for (var j = -r; j <= r; j++) {
          final xx = (x + j).clamp(0, size - 1);
          final i = (y * size + xx) * 4;
          final w = k[j + r];
          a += rgba[i] * w;
          b += rgba[i + 1] * w;
          c += rgba[i + 2] * w;
        }
        final o = (y * size + x) * 3;
        tmp[o] = a;
        tmp[o + 1] = b;
        tmp[o + 2] = c;
      }
    }
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        double a = 0, b = 0, c = 0;
        for (var j = -r; j <= r; j++) {
          final yy = (y + j).clamp(0, size - 1);
          final o = (yy * size + x) * 3;
          final w = k[j + r];
          a += tmp[o] * w;
          b += tmp[o + 1] * w;
          c += tmp[o + 2] * w;
        }
        final o = (y * size + x) * 3;
        res[o] = a;
        res[o + 1] = b;
        res[o + 2] = c;
      }
    }
    final px = Uint8List(n * 4);
    for (var i = 0; i < n; i++) {
      px[i * 4] = res[i * 3].round().clamp(0, 255);
      px[i * 4 + 1] = res[i * 3 + 1].round().clamp(0, 255);
      px[i * 4 + 2] = res[i * 3 + 2].round().clamp(0, 255);
      px[i * 4 + 3] = 255;
    }
    return px;
  }

  static const inset = 0.06, corner = 0.12, featherSigma = 0.025;
  static const glowOut = 128;
  static const glowSat = 1.20, glowVal = 1.15, glowBlurSigma = 12.0;

  // Blur, upscale and the glow all run in an isolate.
  // The UI thread only uploads the finished pixels (no Picture.toImage).
  static Future<CoverArt> build(String url, Uint8List rgba64) async {
    final (spotPx, brightPx, glowPx, dominant) = await Isolate.run(() {
      final d = CoverColor.dominant(rgba64, source);
      final blurred = blur(rgba64, source);
      return (
        feather(blurred, source, out),
        feather(blurred, source, out, gain: brightGain),
        focusGlow(rgba64, source, glowOut),
        d?.toARGB32(),
      );
    });
    Future<ui.Image> upload(Uint8List px, int size) {
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(px, size, size, ui.PixelFormat.rgba8888, done.complete);
      return done.future;
    }

    // The halo first, so Focus can fade it in without waiting on the wash spots.
    final glow = await upload(glowPx, glowOut);
    final spot = await upload(spotPx, out);
    final bright = await upload(brightPx, out);
    return CoverArt(
      url: url,
      spot: spot,
      bright: bright,
      glow: glow,
      dominant: dominant == null ? null : Color(dominant),
    );
  }


  // v6.1 Focus glow: fill a dark frame with a local smear, boost S/V on the
  // 64 px source, Gaussian σ=12, then a circular alpha of 0.55 to the cover
  // edge (r=1/1.6) that smoothsteps to 0 on the inscribed circle.
  static Uint8List focusGlow(Uint8List rgba, int size, int out) {
    final n = size * size;
    final luma = Float64List(n);
    for (var i = 0; i < n; i++) {
      final o = i * 4;
      luma[i] = 0.2126 * rgba[o] + 0.7152 * rgba[o + 1] + 0.0722 * rgba[o + 2];
    }
    final emit = Float64List(n);
    for (var i = 0; i < n; i++) {
      var e = ((luma[i] / 255) - 0.06) / 0.16;
      if (e < 0) e = 0;
      if (e > 1) e = 1;
      emit[i] = e * e * (3 - 2 * e);
    }
    final pr = Float64List(n), pg = Float64List(n), pb = Float64List(n), pa = Float64List(n);
    for (var i = 0; i < n; i++) {
      final o = i * 4;
      final e = emit[i];
      pr[i] = rgba[o] * e;
      pg[i] = rgba[o + 1] * e;
      pb[i] = rgba[o + 2] * e;
      pa[i] = e * 255;
    }
    _blurChannel(pr, size, 6);
    _blurChannel(pg, size, 6);
    _blurChannel(pb, size, 6);
    _blurChannel(pa, size, 6);
    final filled = Uint8List(n * 4);
    for (var i = 0; i < n; i++) {
      final o = i * 4;
      final e = emit[i];
      final a = math.max(pa[i] / 255.0, 1e-6);
      final sr = (pr[i] / a).clamp(0.0, 255.0);
      final sg = (pg[i] / a).clamp(0.0, 255.0);
      final sb = (pb[i] / a).clamp(0.0, 255.0);
      filled[o] = (rgba[o] * e + sr * (1 - e)).round().clamp(0, 255);
      filled[o + 1] = (rgba[o + 1] * e + sg * (1 - e)).round().clamp(0, 255);
      filled[o + 2] = (rgba[o + 2] * e + sb * (1 - e)).round().clamp(0, 255);
      filled[o + 3] = 255;
    }
    // Boost S and V, then the r=12 blur.
    _boostSatVal(filled, n, glowSat, glowVal);
    final blurred = blur(filled, size, sigma: glowBlurSigma);

    final dst = Uint8List(out * out * 4);
    if (out <= 1 || size <= 0) return dst;
    final scale = (size - 1) / (out - 1);
    for (var y = 0; y < out; y++) {
      final fy = y * scale;
      final y0 = fy.floor();
      final y1 = math.min(y0 + 1, size - 1);
      final ty = fy - y0;
      for (var x = 0; x < out; x++) {
        final fx = x * scale;
        final x0 = fx.floor();
        final x1 = math.min(x0 + 1, size - 1);
        final tx = fx - x0;
        int ch(int xx, int yy, int c) => blurred[(yy * size + xx) * 4 + c];
        double lerp(int c) {
          final a = ch(x0, y0, c) * (1 - tx) + ch(x1, y0, c) * tx;
          final b = ch(x0, y1, c) * (1 - tx) + ch(x1, y1, c) * tx;
          return a * (1 - ty) + b * ty;
        }

        final cx = (out - 1) / 2.0, cy = (out - 1) / 2.0;
        final r = math.sqrt((x - cx) * (x - cx) + (y - cy) * (y - cy)) / (out * 0.50);
        const rFull = 1.0 / FocusGeo.halo;
        var fade = 1.0 - ((r - rFull) / (1.0 - rFull)).clamp(0.0, 1.0);
        fade = fade * fade * (3 - 2 * fade);
        final o = (y * out + x) * 4;
        dst[o] = lerp(0).round().clamp(0, 255);
        dst[o + 1] = lerp(1).round().clamp(0, 255);
        dst[o + 2] = lerp(2).round().clamp(0, 255);
        dst[o + 3] = (fade * FocusGeo.haloAlpha * 255).round().clamp(0, 255);
      }
    }
    return dst;
  }

  static void _boostSatVal(Uint8List rgb, int n, double satK, double valK) {
    for (var i = 0; i < n; i++) {
      final o = i * 4;
      final r = rgb[o] / 255.0, g = rgb[o + 1] / 255.0, b = rgb[o + 2] / 255.0;
      final mx = math.max(r, math.max(g, b));
      final mn = math.min(r, math.min(g, b));
      final df = mx - mn;
      final s = mx > 1e-8 ? df / math.max(mx, 1e-8) : 0.0;
      final s2 = (s * satK).clamp(0.0, 1.0);
      final v2 = (mx * valK).clamp(0.0, 1.0);
      double rr, gg, bb;
      if (df <= 1e-8) {
        rr = gg = bb = v2;
      } else {
        final k = v2 * s2 / df;
        final base = v2 * (1 - s2);
        rr = base + (r - mn) * k;
        gg = base + (g - mn) * k;
        bb = base + (b - mn) * k;
      }
      rgb[o] = (rr * 255).round().clamp(0, 255);
      rgb[o + 1] = (gg * 255).round().clamp(0, 255);
      rgb[o + 2] = (bb * 255).round().clamp(0, 255);
    }
  }

  // Bilinear scale of a square image, then a blurred rounded-rect alpha mask.
  static Uint8List feather(
    Uint8List src,
    int srcSize,
    int out, {
    double gain = 1,
    double inset = inset,
    double feather = featherSigma,
  }) {
    final dst = Uint8List(out * out * 4);
    if (out <= 1 || srcSize <= 0) return dst;
    final scale = (srcSize - 1) / (out - 1);
    for (var y = 0; y < out; y++) {
      final fy = y * scale;
      final y0 = fy.floor();
      final y1 = math.min(y0 + 1, srcSize - 1);
      final ty = fy - y0;
      for (var x = 0; x < out; x++) {
        final fx = x * scale;
        final x0 = fx.floor();
        final x1 = math.min(x0 + 1, srcSize - 1);
        final tx = fx - x0;
        int ch(int xx, int yy, int c) => src[(yy * srcSize + xx) * 4 + c];
        double lerp(int c) {
          final a = ch(x0, y0, c) * (1 - tx) + ch(x1, y0, c) * tx;
          final b = ch(x0, y1, c) * (1 - tx) + ch(x1, y1, c) * tx;
          return a * (1 - ty) + b * ty;
        }

        final o = (y * out + x) * 4;
        dst[o] = (lerp(0) * gain).round().clamp(0, 255);
        dst[o + 1] = (lerp(1) * gain).round().clamp(0, 255);
        dst[o + 2] = (lerp(2) * gain).round().clamp(0, 255);
        dst[o + 3] = 255;
      }
    }
    final pad = out * inset;
    final inner = math.max(0.0, out - 2 * pad);
    final radius = inner * corner;
    final mask = Float64List(out * out);
    final left = pad, top = pad, right = out - pad, bottom = out - pad;
    final cx = (left + right) / 2, cy = (top + bottom) / 2;
    final hw = (right - left) / 2, hh = (bottom - top) / 2;
    for (var y = 0; y < out; y++) {
      for (var x = 0; x < out; x++) {
        final dx = (x + 0.5 - cx).abs() - (hw - radius);
        final dy = (y + 0.5 - cy).abs() - (hh - radius);
        final ox = math.max(dx, 0.0), oy = math.max(dy, 0.0);
        final sd = math.sqrt(ox * ox + oy * oy) + math.min(math.max(dx, dy), 0.0) - radius;
        mask[y * out + x] = sd < 0 ? 1.0 : 0.0;
      }
    }
    _blurChannel(mask, out, out * feather);
    for (var i = 0; i < out * out; i++) {
      dst[i * 4 + 3] = (255 * mask[i].clamp(0.0, 1.0)).round();
    }
    return dst;
  }

  static void _blurChannel(Float64List src, int size, double sigma) {
    if (sigma <= 0 || size <= 0) return;
    final r = (sigma * 3).ceil();
    final k = List<double>.generate(
      2 * r + 1,
      (i) => math.exp(-((i - r) * (i - r)) / (2 * sigma * sigma)),
    );
    final sum = k.reduce((a, b) => a + b);
    for (var i = 0; i < k.length; i++) {
      k[i] /= sum;
    }
    final tmp = Float64List(size * size);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        var a = 0.0;
        for (var j = -r; j <= r; j++) {
          a += src[y * size + (x + j).clamp(0, size - 1)] * k[j + r];
        }
        tmp[y * size + x] = a;
      }
    }
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        var a = 0.0;
        for (var j = -r; j <= r; j++) {
          a += tmp[(y + j).clamp(0, size - 1) * size + x] * k[j + r];
        }
        src[y * size + x] = a;
      }
    }
  }
}

class WaveformCache {
  WaveformCache(this._fetch, {this.capacity = 48});

  final Future<String?> Function(Uri url) _fetch;
  final int capacity;
  final _cache = <String, Future<List<double>?>>{};

  static Uri? jsonUri(String? waveformUrl) {
    if (waveformUrl == null) return null;
    final u = Uri.tryParse(waveformUrl);
    if (u == null ||
        u.scheme != 'https' ||
        !(u.host == 'sndcdn.com' || u.host.endsWith('.sndcdn.com'))) {
      return null;
    }
    final path = u.path.endsWith('.png')
        ? '${u.path.substring(0, u.path.length - 4)}.json'
        : u.path;
    return path.endsWith('.json') ? Uri(scheme: 'https', host: u.host, path: path) : null;
  }

  static List<double>? parse(String? body) {
    if (body == null) return null;
    try {
      final j = jsonDecode(body);
      final raw = j is Map ? j['samples'] : null;
      if (raw is! List || raw.length < 64) return null;
      final s = [for (final v in raw) v is num ? v.toDouble() : 0.0];
      final mx = s.reduce(math.max);
      if (mx <= 0) return null;
      return [for (final v in s) v / mx];
    } catch (_) {
      return null;
    }
  }

  Future<List<double>?> load(String? waveformUrl) {
    final uri = jsonUri(waveformUrl);
    if (uri == null) return Future.value(null);
    final key = uri.toString();
    final hit = _cache.remove(key);
    if (hit != null) return _cache[key] = hit;
    if (_cache.length >= capacity) _cache.remove(_cache.keys.first);
    return _cache[key] = _fetch(uri).then(parse, onError: (_) => null);
  }
}

typedef Beat = ({double ms, double intensity});

class BeatDetector {
  BeatDetector(this.samples, this.durationMs) : beats = detect(samples, durationMs);

  final List<double> samples;
  final int durationMs;
  final List<Beat> beats;

  static const floor = 0.12;
  static const minGapMs = 250.0;

  static const minRise = 0.025;
  static const fillIntensity = 0.35;
  static const loud = 0.55;

  static const lateMs = 250.0;

  int get detected => beats.where((b) => b.intensity != fillIntensity).length;

  // Rise peaks above mean + 0.4σ (±2 s); loud beatless stretches get fill pulses.
  static List<Beat> detect(List<double> raw, int durationMs) {
    final n = raw.length;
    if (n < 8 || durationMs <= 0) return const [];
    final mx = raw.reduce(math.max);
    if (mx <= 0) return const [];
    final s = [for (final v in raw) v / mx];
    final msPer = durationMs / n;
    final rise = List<double>.filled(n, 0);
    for (var i = 2; i < n; i++) {
      rise[i] = math.max(0, s[i] - math.min(s[i - 1], s[i - 2]));
    }
    final w = math.max(4, (2000 / msPer).round());
    final sum = <double>[0], sq = <double>[0];
    for (final v in rise) {
      sum.add(sum.last + v);
      sq.add(sq.last + v * v);
    }
    final found = <Beat>[];
    var last = double.negativeInfinity;
    for (var i = 2; i < n - 1; i++) {
      final a = math.max(0, i - w), b = math.min(n, i + w + 1);
      final mean = (sum[b] - sum[a]) / (b - a);
      final sd = math.sqrt(math.max(0, (sq[b] - sq[a]) / (b - a) - mean * mean));
      final thr = math.max(minRise, mean + 0.4 * sd);
      final t = i * msPer;
      final o = rise[i];
      if (s[i] >= floor &&
          o > thr &&
          o >= rise[i - 1] &&
          o >= rise[i + 1] &&
          t - last >= minGapMs) {
        final k = (0.5 + 0.5 * (o - thr) / thr).clamp(0.45, 1.2);
        found.add((ms: t, intensity: k * math.min(1.0, 0.4 + s[i])));
        last = t;
      }
    }
    final gaps = [
      for (var i = 1; i < found.length; i++)
        if (found[i].ms - found[i - 1].ms < 900) found[i].ms - found[i - 1].ms,
    ]..sort();
    final step = gaps.length >= 8 ? gaps[gaps.length ~/ 2].clamp(400.0, 700.0) : 500.0;
    final level = <double>[0];
    for (final v in s) {
      level.add(level.last + v);
    }
    final l = math.max(1, (1000 / msPer).round());
    final fill = <Beat>[];
    final marks = [double.negativeInfinity, for (final b in found) b.ms];
    for (var m = 0; m < marks.length; m++) {
      final end = m + 1 < marks.length ? marks[m + 1] : durationMs.toDouble();
      for (var t = math.max(marks[m] + step, 0.0); t < end - step * 0.6; t += step) {
        final i = math.min(n - 1, t ~/ msPer);
        final a = math.max(0, i - l), b = math.min(n, i + l + 1);
        if ((level[b] - level[a]) / (b - a) < loud) continue;
        var j = i;
        for (final q in [i - 1, i + 1]) {
          if (q >= 0 && q < n && s[q] > s[j]) j = q;
        }
        fill.add((ms: j * msPer, intensity: fillIntensity));
      }
    }
    final all = [...found, ...fill]..sort((x, y) => x.ms.compareTo(y.ms));
    final out = <Beat>[];
    for (var i = 0; i < all.length; i++) {
      final b = all[i];
      if (b.intensity == fillIntensity) {
        final next = i + 1 < all.length ? all[i + 1].ms : double.infinity;
        if ((out.isNotEmpty && b.ms - out.last.ms < minGapMs) || next - b.ms < minGapMs) {
          continue;
        }
      }
      out.add(b);
    }
    return out;
  }

  int _next = 0;
  double? _lastPos;

  double? step(double posMs) {
    final prev = _lastPos;
    _lastPos = posMs;
    if (prev == null || (posMs - prev).abs() > 1000) {
      _next = 0;
      while (_next < beats.length && beats[_next].ms <= posMs) {
        _next++;
      }
      return null;
    }
    double? hit;
    while (_next < beats.length && beats[_next].ms <= posMs) {
      if (posMs - beats[_next].ms <= lateMs) hit = beats[_next].intensity;
      _next++;
    }
    return hit;
  }
}

@immutable
class PulseFrame {
  const PulseFrame(this.scale, this.bright);

  static const rest = PulseFrame(1, 0);

  final double scale, bright;

  bool get isRest => scale == 1 && bright == 0;

  @override
  bool operator ==(Object other) =>
      other is PulseFrame && other.scale == scale && other.bright == bright;

  @override
  int get hashCode => Object.hash(scale, bright);

  @override
  String toString() => 'PulseFrame($scale, +$bright)';
}

class PulseEnvelope {
  static const riseMs = 80.0, decayMs = 300.0, releaseMs = 400.0;
  static const scaleMax = 0.06, brightMax = 0.08;

  static double ease(double t) {
    final u = 1 - t.clamp(0.0, 1.0);
    return 1 - u * u * u;
  }

  static PulseFrame beatAt(double t, {double intensity = 1}) {
    final env = t < 0
        ? 0.0
        : t < riseMs
        ? ease(t / riseMs)
        : t < riseMs + decayMs
        ? 1 - ease((t - riseMs) / decayMs)
        : 0.0;
    return PulseFrame(
      1 + math.min(scaleMax, 0.04 * intensity) * env,
      math.min(brightMax, 0.07 * intensity) * env,
    );
  }

  bool _release = false;
  double _start = 0;
  double _fromS = 0, _fromB = 0, _peakS = 0, _peakB = 0;
  bool _idle = true;

  PulseFrame at(double now) {
    if (_idle) return PulseFrame.rest;
    final t = now - _start;
    double s, b;
    if (_release) {
      final k = 1 - ease(t / releaseMs);
      s = _fromS * k;
      b = _fromB * k;
      if (t >= releaseMs) _idle = true;
    } else if (t < riseMs) {
      final k = ease(t / riseMs);
      s = _fromS + (_peakS - _fromS) * k;
      b = _fromB + (_peakB - _fromB) * k;
    } else if (t < riseMs + decayMs) {
      final k = 1 - ease((t - riseMs) / decayMs);
      s = _peakS * k;
      b = _peakB * k;
    } else {
      _idle = true;
      return PulseFrame.rest;
    }
    if (_idle) return PulseFrame.rest;
    return PulseFrame(1 + s, b);
  }

  bool isRest(double now) => at(now).isRest;

  void beat(double now, double intensity) {
    final cur = at(now);
    _fromS = cur.scale - 1;
    _fromB = cur.bright;
    _peakS = math.min(scaleMax, 0.04 * intensity);
    _peakB = math.min(brightMax, 0.07 * intensity);
    _start = now;
    _release = false;
    _idle = false;
  }

  void release(double now) {
    if (_idle || _release) return;
    final cur = at(now);
    if (_idle) return;
    _fromS = cur.scale - 1;
    _fromB = cur.bright;
    _start = now;
    _release = true;
  }
}

class CoverScene {
  CoverScene({required this.player, this.waveforms, this.waveformUrlOf}) {
    player.addListener(_sync);
    _sync();
  }

  final PlayerController player;
  final WaveformCache? waveforms;

  final Future<String?> Function(Track track)? waveformUrlOf;
  final art = ValueNotifier<CoverArt?>(null);
  final wave = ValueNotifier<List<double>?>(null);
  final pulse = ValueNotifier<PulseFrame>(PulseFrame.rest);

  final _done = <String, CoverArt>{};
  String? _artUrl;
  String? _warmUrl;
  int? _waveId;
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageStream? _warmStream;
  ImageStreamListener? _warmListener;
  bool _disposed = false;

  void _sync() {
    final t = player.current;
    final u = t?.artworkUrl;
    final artUrl = u == null || isDefaultArt(u) ? null : u;
    if (artUrl != _artUrl) {
      _artUrl = artUrl;
      _loadArt(artUrl);
    }
    if (t?.id != _waveId) {
      _waveId = t?.id;
      wave.value = null;
      if (t != null && waveforms != null) unawaited(_loadWave(t));
      _warm(_nextArtUrl());
    }
  }

  String? _nextArtUrl() {
    final next = player.upNext;
    if (next.isEmpty) return null;
    final u = next.first.artworkUrl;
    return u == null || isDefaultArt(u) ? null : u;
  }

  // Builds the next track's art ahead of time, so the backdrop and the cover
  // halo have their colours ready the moment the track changes.
  void _warm(String? url) {
    if (url == _warmUrl) return;
    _dropWarm();
    _warmUrl = url;
    if (url == null || url == _artUrl || _done.containsKey(url)) return;
    final base = ArtCache.override?.call(url) ?? CachedArt(url);
    final stream = ResizeImage(
      base,
      width: CoverArt.source,
      height: CoverArt.source,
    ).resolve(ImageConfiguration.empty);
    _warmListener = ImageStreamListener((info, _) async {
      _dropWarm();
      final data = await info.image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = info.image.width, h = info.image.height;
      info.dispose();
      if (_disposed || data == null) return;
      if (w != CoverArt.source || h != CoverArt.source) return;
      final result = await CoverArt.build(url, data.buffer.asUint8List());
      if (!_disposed) _remember(url, result);
    }, onError: (_, _) {});
    _warmStream = stream..addListener(_warmListener!);
  }

  void _dropWarm() {
    if (_warmListener != null) _warmStream?.removeListener(_warmListener!);
    _warmStream = null;
    _warmListener = null;
  }

  void _remember(String url, CoverArt art) {
    if (_done.length >= 8) _done.remove(_done.keys.first);
    _done[url] = art;
  }

  Future<void> _loadWave(Track t) async {
    var url = t.waveformUrl;
    if (url == null) {
      try {
        url = await waveformUrlOf?.call(t);
      } catch (_) {}
    }
    if (_disposed || _waveId != t.id) return;
    final s = await waveforms!.load(url);
    if (_disposed || _waveId != t.id) return;
    wave.value = s;
    DiagLog.write(
      'pulse: track ${t.id} waveform '
      '${url == null
          ? 'no url'
          : s == null
          ? 'failed'
          : '${s.length} samples'}'
      '${t.waveformUrl == null && url != null ? ' (url looked up)' : ''}',
    );
  }

  void _loadArt(String? url) {
    _stopStream();
    if (url == null) {
      art.value = null;
      return;
    }
    final hit = _done.remove(url);
    if (hit != null) {
      _done[url] = hit;
      art.value = hit;
      return;
    }
    final base = ArtCache.override?.call(url) ?? CachedArt(url);
    final stream = ResizeImage(
      base,
      width: CoverArt.source,
      height: CoverArt.source,
    ).resolve(ImageConfiguration.empty);
    _listener = ImageStreamListener(
      (info, _) async {
        final data = await info.image.toByteData(format: ui.ImageByteFormat.rawRgba);
        final w = info.image.width, h = info.image.height;
        info.dispose();
        if (_disposed || _artUrl != url || data == null) return;
        if (w != CoverArt.source || h != CoverArt.source) return;
        final result = await CoverArt.build(url, data.buffer.asUint8List());
        if (_disposed) return;
        _remember(url, result);
        if (_artUrl == url) art.value = result;
      },
      onError: (_, _) {
        if (_artUrl == url) art.value = null;
      },
    );
    _stream = stream..addListener(_listener!);
  }

  void _stopStream() {
    if (_listener != null) _stream?.removeListener(_listener!);
    _stream = null;
    _listener = null;
  }

  void dispose() {
    _disposed = true;
    player.removeListener(_sync);
    _stopStream();
    _dropWarm();
    art.dispose();
    wave.dispose();
    pulse.dispose();
  }
}

class CoverSceneHost extends StatefulWidget {
  const CoverSceneHost({super.key, required this.scene, required this.child});

  final CoverScene scene;
  final Widget child;

  @override
  State<CoverSceneHost> createState() => _CoverSceneHostState();
}

class _CoverSceneHostState extends State<CoverSceneHost> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _env = PulseEnvelope();
  AppServices? _app;
  BeatDetector? _beats;
  bool _reduce = false;
  double _now = 0;
  double _pos = 0, _posAt = 0;

  CoverScene get _scene => widget.scene;

  @override
  void initState() {
    super.initState();
    _scene.wave.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final system = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final app = AppScope.of(context);
    app.reduceMotion.applySystem(system);
    _reduce = app.reduceMotion.value;
    if (app != _app) {
      _unlisten();
      _app = app;
      app.player.addListener(_sync);
      app.player.position.addListener(_onPosition);
      app.window.active.addListener(_sync);
      app.pulse.addListener(_sync);
      app.reduceMotion.addListener(_sync);
    }
    _sync();
  }

  @override
  void didUpdateWidget(CoverSceneHost old) {
    super.didUpdateWidget(old);
    if (old.scene != widget.scene) {
      old.scene.wave.removeListener(_sync);
      widget.scene.wave.addListener(_sync);
      _sync();
    }
  }

  void _unlisten() {
    final a = _app;
    if (a == null) return;
    a.player.removeListener(_sync);
    a.player.position.removeListener(_onPosition);
    a.window.active.removeListener(_sync);
    a.pulse.removeListener(_sync);
    a.reduceMotion.removeListener(_sync);
  }

  bool get _want {
    final a = _app;
    return a != null &&
        a.pulse.value &&
        !_reduce &&
        a.window.active.value &&
        a.player.playing &&
        _beats != null;
  }

  void _onPosition() {
    _pos = _app!.player.position.value.inMilliseconds.toDouble();
    _posAt = _now;
  }

  void _sync() {
    final a = _app;
    if (a == null) return;
    final wave = _scene.wave.value;
    final dur = a.player.current?.durationMs ?? 0;
    if (wave == null) {
      _beats = null;
    } else if (_beats?.samples != wave || _beats?.durationMs != dur) {
      final b = _beats = BeatDetector(wave, dur);
      final min = dur / 60000;
      DiagLog.write(
        'pulse: track ${a.player.current?.id} ${wave.length} samples, '
        '${b.beats.length} beats (${b.detected} detected), '
        '${min > 0 ? (b.beats.length / min).round() : 0}/min',
      );
    }
    _logGate(a);
    if (_want) {
      if (!_ticker.isActive) {
        _now = 0;
        _onPosition();
        _ticker.start();
      }
    } else if (_ticker.isActive) {
      _env.release(_now);
    }
  }

  String? _gate;

  void _logGate(AppServices a) {
    final g =
        'pulse=${a.pulse.value} reduceMotion=$_reduce '
        'focused=${a.window.active.value} playing=${a.player.playing} '
        'beats=${_beats != null}';
    if (g == _gate) return;
    _gate = g;
    DiagLog.write('pulse gate ${_want ? 'on' : 'off'}: $g');
  }

  void _tick(Duration elapsed) {
    _now = elapsed.inMicroseconds / 1000;
    if (_want) {
      final est = _pos + math.min(_now - _posAt, 500.0);
      final hit = _beats!.step(est);
      if (hit != null && hit > 0) _env.beat(_now, hit);
    } else {
      _env.release(_now);
    }
    final f = _env.at(_now);
    _scene.pulse.value = f;
    if (!_want && f.isRest) _ticker.stop();
  }

  @override
  void dispose() {
    _unlisten();
    _scene.wave.removeListener(_sync);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CoverSceneScope(scene: widget.scene, child: widget.child);
}

class CoverSceneScope extends InheritedWidget {
  const CoverSceneScope({super.key, required this.scene, required super.child});

  final CoverScene scene;

  static CoverScene? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CoverSceneScope>()?.scene;

  @override
  bool updateShouldNotify(CoverSceneScope old) => old.scene != scene;
}

Widget _crossfade(Widget child) => AnimatedSwitcher(
  duration: const Duration(milliseconds: 600),
  switchInCurve: Curves.linear,
  // The outgoing layer stays opaque until removed, so nothing shows through mid-fade.
  switchOutCurve: const Threshold(0),
  child: child,
);

class CoverBackground extends StatelessWidget {
  const CoverBackground({super.key, this.scene, this.focus, this.glow});

  final CoverScene? scene;

  // Focus mode progress, 0..1.
  final Animation<double>? focus;

  // Glow / Focus-wash fade (Interval of the 540 ms controller, or 150 ms
  // when motion is reduced). The Focus wash stays up while this is 1 and
  // cross-fades on a track change.
  final Animation<double>? glow;

  static const coverShare = 0.70;

  static const nightGain = 0.58, lightGain = 0.68;

  static List<double> tone(bool night) {
    final k = night ? nightGain : lightGain;
    final o = night ? 0.0 : 255 * (1 - k);
    return <double>[k, 0, 0, 0, o, 0, k, 0, 0, o, 0, 0, k, 0, o, 0, 0, 0, 1, 0];
  }

  static Rect coverRect(Size size) {
    final top = Dp.topBar, h = size.height - Dp.topBar - Dp.contentBottom;
    final side = math.min(h * coverShare, size.width * 0.9);
    return Rect.fromCenter(center: Offset(size.width / 2, top + h / 2), width: side, height: side);
  }

  static final _zoom = Tween<double>(begin: 1, end: 1 + FocusGeo.zoom);

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = scene;
    if (s == null) return SmokeBackground(active: app.window.active);
    final c = AgColors.of(context);
    final f = focus ?? kAlwaysDismissedAnimation;
    final g = glow ?? kAlwaysDismissedAnimation;
    return ListenableBuilder(
      listenable: Listenable.merge([app.tint, app.focus, g, s.art]),
      builder: (context, _) {
        Widget wash() {
          // The fading wash on the way into Focus is a snapshot; do not tint
          // it from a new track while g > 0.
          final art = app.tint.value ? s.art.value : null;
          final d = art?.dominant;
          if (art == null) {
            return _crossfade(
              SmokeBackground(key: const ValueKey('smoke'), active: app.window.active),
            );
          }
          final tint = d == null ? c.washBase : CoverColor.windowTint(d, night: c.isNight);
          return _crossfade(
            Stack(
              key: const ValueKey('cover'),
              fit: StackFit.expand,
              children: [
                // Two ready layers cross-fade on a new tint; the wash itself
                // is painted once per colour, never per frame.
                _crossfade(
                  RepaintBoundary(
                    key: ValueKey('wash|${tint.toARGB32()}|${c.washBase.toARGB32()}'),
                    child: CustomPaint(
                      painter: WashPainter(tint: tint, base: c.washBase, dot: c.washDot),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
                LayoutBuilder(
                  builder: (context, box) => Stack(
                    children: [
                      Positioned.fromRect(
                        rect: coverRect(box.biggest),
                        child: ScaleTransition(
                          scale: f.drive(_zoom),
                          child: RepaintBoundary(
                            child: ColorFiltered(
                              colorFilter: ColorFilter.matrix(tone(c.isNight)),
                              child: _crossfade(
                                _Spot(key: ValueKey(art.url), art: art, pulse: s.pulse),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        Widget focusWash() {
          final art = app.tint.value ? s.art.value : null;
          final d = art?.dominant;
          final tint = d == null ? c.washBase : CoverColor.windowTint(d, night: c.isNight);
          return _crossfade(
            RepaintBoundary(
              key: ValueKey('focus-wash|${tint.toARGB32()}|${c.washBase.toARGB32()}'),
              child: CustomPaint(
                painter: WashPainter(
                  tint: tint,
                  base: c.washBase,
                  dot: c.washDot,
                  dither: true,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          );
        }

        return Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(key: ValueKey('focus-base'), color: AgColors.nightWash),
            if (g.value > 0)
              FadeTransition(opacity: g, child: TickerMode(enabled: g.value > 0, child: focusWash())),
            if (g.value < 1)
              FadeTransition(
                opacity: ReverseAnimation(g),
                child: TickerMode(enabled: g.value == 0, child: wash()),
              ),
          ],
        );
      },
    );
  }
}

class WashPainter extends CustomPainter {
  WashPainter({
    required this.tint,
    required this.base,
    required this.dot,
    this.dither = false,
    this.origin = Offset.zero,
    this.windowSize,
  });

  final Color tint, base, dot;
  final bool dither;
  final Offset origin;
  final Size? windowSize;

  static double mixAt(double r) {
    final t = ((r - 0.15) / 1.05).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final space = windowSize ?? size;
    final rect = Offset.zero & size;
    canvas.save();
    canvas.clipRect(rect, doAntiAlias: false);
    canvas.translate(-origin.dx, -origin.dy);
    final centre = Offset(space.width * 0.50, space.height * 0.42);
    final rx = space.width * 0.55, ry = space.height * 0.62;
    const steps = 24;
    final stops = [for (var i = 0; i <= steps; i++) i / steps];
    final m = Matrix4.identity()
      ..translateByDouble(centre.dx, centre.dy, 0, 1)
      ..scaleByDouble(1, ry / rx, 1, 1)
      ..translateByDouble(-centre.dx, -centre.dy, 0, 1);
    final washRect = Offset.zero & space;
    canvas.drawRect(
      washRect,
      Paint()
        ..shader = ui.Gradient.radial(
          centre,
          rx * 1.2,
          [for (final t in stops) Color.lerp(tint, base, mixAt(t * 1.2))!],
          stops,
          TileMode.clamp,
          m.storage,
        ),
    );
    if (dither) {
      DitherTile.ensure();
      final img = DitherTile.image;
      if (img != null) {
        canvas.drawRect(
          washRect,
          Paint()
            ..shader = ui.ImageShader(
              img,
              TileMode.repeated,
              TileMode.repeated,
              Matrix4.identity().storage,
            )
            ..blendMode = BlendMode.hardLight,
        );
      }
    } else {
      DotGridPainter(dot, dot: 1.3).paint(canvas, space);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(WashPainter old) =>
      old.tint != tint ||
      old.base != base ||
      old.dot != dot ||
      old.dither != dither ||
      old.origin != origin ||
      old.windowSize != windowSize;
}

class _Spot extends StatelessWidget {
  const _Spot({super.key, required this.art, required this.pulse});

  final CoverArt art;
  final ValueListenable<PulseFrame> pulse;

  @override
  Widget build(BuildContext context) {
    Widget img(ui.Image i) =>
        RawImage(image: i, fit: BoxFit.fill, filterQuality: FilterQuality.medium);
    return ValueListenableBuilder<PulseFrame>(
      valueListenable: pulse,
      builder: (context, f, _) => Transform.scale(
        scale: f.scale,
        child: Stack(
          fit: StackFit.expand,
          children: [
            img(art.spot),
            if (f.bright > 0)
              Opacity(
                opacity: (f.bright / (CoverArt.brightGain - 1)).clamp(0.0, 1.0),
                child: img(art.bright),
              ),
          ],
        ),
      ),
    );
  }
}

class DitherTile {
  static ui.Image? image;
  static bool _loading = false;
  static const size = 256;

  static void ensure() {
    if (image != null || _loading) return;
    _loading = true;
    final px = Uint8List(size * size * 4);
    final rng = math.Random(11);
    for (var i = 0; i < size * size; i++) {
      final u1 = math.max(rng.nextDouble(), 1e-12);
      final u2 = rng.nextDouble();
      final g = math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2) * 0.45;
      final v = (128 + g).round().clamp(0, 255);
      final o = i * 4;
      px[o] = px[o + 1] = px[o + 2] = v;
      px[o + 3] = 255;
    }
    ui.decodeImageFromPixels(px, size, size, ui.PixelFormat.rgba8888, (img) {
      image = img;
    });
  }
}

