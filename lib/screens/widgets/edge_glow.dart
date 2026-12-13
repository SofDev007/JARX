// The edge glow: soft colours of light running around the screen's edges,
// like Siri's on iPhone. Shown when someone turns Jarvix on by hand, and for
// 5 s whenever the Jarvix chat opens (blob tap or Settings).

import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Lights up the screen's edges for [duration], above everything; taps go
/// through it. Call it after a route is pushed, not before: the Navigator
/// puts a new route above overlay entries added earlier.
void showEdgeGlow(BuildContext context,
    {Duration duration = const Duration(milliseconds: 2600)}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
      builder: (_) =>
          EdgeGlow(duration: duration, onDone: () => entry.remove()));
  overlay.insert(entry);
}

class EdgeGlow extends StatefulWidget {
  const EdgeGlow(
      {super.key,
      required this.onDone,
      this.radius = 10,
      this.duration = const Duration(milliseconds: 2600)});
  final VoidCallback onDone;
  final Duration duration;

  /// Corner radius of the glow. Small on purpose: a phone with rounder
  /// corners hides the glow's corner under its own screen edge, while a big
  /// radius on a squarer screen (realme 5 Pro) cut the corners inwards.
  final double radius;

  @override
  State<EdgeGlow> createState() => _EdgeGlowState();
}

class _EdgeGlowState extends State<EdgeGlow>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: widget.duration);

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => CustomPaint(
              size: Size.infinite,
              painter: EdgeGlowPainter(_c.value, widget.radius),
            ),
          ),
        ),
      );
}

/// [t] 0..1 through the glow: fades in, the colours travel about one turn
/// around the edge, then it fades out.
class EdgeGlowPainter extends CustomPainter {
  EdgeGlowPainter(this.t, this.radius);
  final double t, radius;

  static const _colors = [
    Color(0xFFFF5EAE), // pink
    Color(0xFFFF8A3D), // orange
    Color(0xFFB46BFF), // purple
    Color(0xFF3D8BFF), // blue
    Color(0xFF2EE6E6), // cyan
    Color(0xFFFF5EAE), // back to pink: no seam
  ];

  /// 0 → 1 → 0 with smooth ends.
  double get opacity {
    if (t < 0.18) return Curves.easeOut.transform(t / 0.18);
    if (t > 0.68) return Curves.easeIn.transform((1 - t) / 0.32);
    return 1;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final o = opacity;
    if (o <= 0) return;
    final rect = Offset.zero & size;
    final shader = SweepGradient(
      colors: _colors,
      transform:
          GradientRotation(Curves.easeInOutSine.transform(t) * math.pi * 2),
    ).createShader(rect);
    // Breathes a little while it's lit.
    final breath = 0.92 + 0.08 * math.sin(t * math.pi * 6);
    // (width, blur, strength): a wide soft haze, a glow, a bright rim. Each
    // stroke is centred ON the screen edge, so its outer half is off screen
    // and the light falls inwards from the very edge, the same on all sides.
    final edge = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    for (final (w, blur, a) in [
      (44.0 * breath, 20.0, 0.42), // soft haze reaching into the screen
      (16.0 * breath, 7.0, 0.75), // glow
      (5.0, 1.2, 1.0), // bright rim
    ]) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..shader = shader
        ..color = Color.fromRGBO(255, 255, 255, a * o);
      if (blur > 0) paint.maskFilter = MaskFilter.blur(BlurStyle.normal, blur);
      canvas.drawRRect(edge, paint);
    }
  }

  @override
  bool shouldRepaint(EdgeGlowPainter old) => old.t != t;
}
