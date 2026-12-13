// JARX Rewind's moving backgrounds: our own patterns (rings, dots,
// stripes, a polar checkerboard, a hand-drawn line), drawn with plain
// canvas calls. Each takes [t], the slide's clock in seconds.

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;

class RewindColors {
  static const ink = Color(0xFF131113);
  static const paper = Color(0xFFF1ECE4);
  static const orange = Color(0xFFFF7A29);
  static const teal = Color(0xFF1FC8B0);
  static const sun = Color(0xFFFFC531);
  static const pink = Color(0xFFFF4D8D);
  static const violet = Color(0xFF8F7BFF);
}

/// Concentric rings around [center] (fractions of the size), rippling
/// outwards; one ring at a time lights up in [accent].
class RingsPainter extends CustomPainter {
  RingsPainter(this.t,
      {this.center = const Offset(.5, 1.05),
      this.fg = RewindColors.paper,
      this.accent = RewindColors.orange,
      this.gap = 26});
  final double t, gap;
  final Offset center;
  final Color fg, accent;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(center.dx * size.width, center.dy * size.height);
    final far = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height)
    ].map((p) => (p - c).distance).reduce(math.max);
    final shift = (t * 18) % (gap * 2);
    final lit = ((t * 1.6).floor() % 9) + 2;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = gap * .62;
    var i = 0;
    for (var r = shift; r < far + gap; r += gap * 2, i++) {
      p.color = i == lit ? accent : fg;
      canvas.drawCircle(c, r, p);
    }
  }

  @override
  bool shouldRepaint(RingsPainter o) => o.t != t;
}

/// A grid of dots; a wave flips them to [accent] and squashes them.
class DotsPainter extends CustomPainter {
  DotsPainter(this.t,
      {this.fg = RewindColors.ink, this.accent = RewindColors.orange});
  final double t;
  final Color fg, accent;

  @override
  void paint(Canvas canvas, Size size) {
    const step = 46.0;
    final p = Paint();
    for (var y = step / 2; y < size.height + step; y += step) {
      for (var x = step / 2; x < size.width + step; x += step) {
        final row = (y / step).floor(), col = (x / step).floor();
        final ox = row.isOdd ? step / 2 : 0.0;
        final wave = math.sin(t * 2.4 - col * .7 - row * .45);
        p.color = wave > .55 ? accent : fg;
        final squash = wave > .2 ? (1 - (wave - .2) * .9).clamp(.18, 1.0) : 1.0;
        canvas.drawOval(
            Rect.fromCenter(
                center: Offset(x + ox, y),
                width: step * .62,
                height: step * .62 * squash),
            p);
      }
    }
  }

  @override
  bool shouldRepaint(DotsPainter o) => o.t != t;
}

/// Vertical stripes whose widths breathe and drift sideways.
class StripesPainter extends CustomPainter {
  StripesPainter(this.t,
      {this.fg = RewindColors.paper, this.accent = RewindColors.violet});
  final double t;
  final Color fg, accent;

  @override
  void paint(Canvas canvas, Size size) {
    const step = 22.0;
    final p = Paint();
    final lit = ((t * 2).floor() % 7);
    var i = 0;
    for (var x = -step * 2 + (t * 30) % (step * 2); x < size.width + step; x += step, i++) {
      final w = step * (.35 + .3 * (1 + math.sin(t * 1.7 + i * .5)) / 2);
      p.color = i % 7 == lit ? accent : fg;
      canvas.drawRect(Rect.fromLTWH(x, 0, w, size.height), p);
    }
  }

  @override
  bool shouldRepaint(StripesPainter o) => o.t != t;
}

/// Rings cut into alternating segments that turn: a hypnotic checkerboard.
class PolarCheckerPainter extends CustomPainter {
  PolarCheckerPainter(this.t,
      {this.fg = RewindColors.ink, this.bg = RewindColors.paper});
  final double t;
  final Color fg, bg;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);
    final c = size.center(Offset.zero);
    final far = size.longestSide * .75;
    const segs = 24;
    final p = Paint()..color = fg;
    var ring = 0;
    for (var r = 18.0; r < far; r += 28 + ring * 2.0, ring++) {
      final w = 24 + ring * 2.0;
      final turn = (ring.isEven ? 1 : -1) * t * .35;
      for (var s = 0; s < segs; s += 2) {
        final a = s * 2 * math.pi / segs + turn;
        final path = Path()
          ..addArc(Rect.fromCircle(center: c, radius: r + w), a, 2 * math.pi / segs)
          ..arcTo(Rect.fromCircle(center: c, radius: r), a + 2 * math.pi / segs,
              -2 * math.pi / segs, false)
          ..close();
        canvas.drawPath(path, p);
      }
    }
  }

  @override
  bool shouldRepaint(PolarCheckerPainter o) => o.t != t;
}

/// A loose hand-drawn line that draws itself in over [drawIn] seconds.
class ScribblePainter extends CustomPainter {
  ScribblePainter(this.t, {this.seed = 1, this.color = RewindColors.paper, this.drawIn = 1.6});
  final double t, drawIn;
  final int seed;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);
    final path = Path()..moveTo(-20, size.height * (.1 + rnd.nextDouble() * .2));
    for (var i = 0; i < 5; i++) {
      path.cubicTo(
        rnd.nextDouble() * size.width,
        rnd.nextDouble() * size.height * .35,
        rnd.nextDouble() * size.width,
        rnd.nextDouble() * size.height * .35,
        (i + 1) * size.width / 4.5,
        size.height * (.05 + rnd.nextDouble() * .3),
      );
    }
    final k = (t / drawIn).clamp(0.0, 1.0);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * k), p);
    }
  }

  @override
  bool shouldRepaint(ScribblePainter o) => o.t != t;
}

/// A pattern filling its box, clipped (for the bands at the top or bottom
/// of a slide).
Widget pattern(CustomPainter painter, {double? height}) => SizedBox(
      height: height,
      width: double.infinity,
      child: ClipRect(child: CustomPaint(painter: painter)),
    );

/// Text that fills the width and never wraps (big numbers and years).
Widget fitText(String s, TextStyle style) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(s, maxLines: 1, style: style),
    );

/// Eases [t] from [from] seconds over [len] seconds to 0..1.
double ease(double t, double from, [double len = .6]) =>
    Curves.easeOutCubic.transform(((t - from) / len).clamp(0.0, 1.0));

/// Slides in from below and fades in, from second [from].
Widget rise(double t, double from, Widget child, {double dy = 40}) {
  final k = ease(t, from);
  return Opacity(
    opacity: k,
    child: Transform.translate(offset: Offset(0, (1 - k) * dy), child: child),
  );
}

/// The heavy display face for headings.
TextStyle display(double size, Color color, {double height = 1.0}) => TextStyle(
      fontFamily: 'Unageo',
      fontWeight: FontWeight.w900,
      fontSize: size,
      height: height,
      color: color,
      letterSpacing: -.5,
    );

TextStyle body(double size, Color color, {FontWeight weight = FontWeight.w500}) =>
    TextStyle(fontFamily: 'Unageo', fontWeight: weight, fontSize: size, color: color, height: 1.3);

/// Grabs [key]'s widget as a PNG.
Future<List<int>?> snapshotPng(GlobalKey key) async {
  final box = key.currentContext?.findRenderObject();
  if (box is! RenderRepaintBoundary) return null;
  final img = await box.toImage(pixelRatio: 3);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  return data?.buffer.asUint8List();
}
