// Christmas: a string of fairy lights across the top of Home, drawn like the
// approved mockup (jarx-releases/mockups/christmas/06_fairy_lights.png and
// home-card-63/v2.html): 18 real bulbs (cap, glass, shine, glow) in three
// drooping swags, softly twinkling.
// Touch (owner, 13 Dec 2026): a tapped bulb lights up bright for 2 s, then
// fades slowly; several tapped light up in the order they were touched; a
// finger run along the string lights them one after another.

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

const fairyBulbColors = [
  Color(0xFFD62839), // red
  Color(0xFF28AA5A), // green
  Color(0xFFFFBE46), // gold
  Color(0xFF5096FF), // blue
  Color(0xFFFF7A29), // orange
];

/// How bright a tapped bulb is [since] seconds after the tap: full for 2 s,
/// then fading smoothly over 1.5 s.
double tappedBoost(double since) {
  if (since < 0 || since >= 3.5) return 0;
  if (since < 2) return 1;
  final x = (since - 2) / 1.5;
  return 1 - (x < .5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2);
}

class FairyLights extends StatefulWidget {
  const FairyLights({super.key, this.height = 46});
  final double height;

  @override
  State<FairyLights> createState() => _FairyLightsState();
}

class _FairyLightsState extends State<FairyLights>
    with SingleTickerProviderStateMixin {
  static const n = 18, sag = 12.0, y0 = 6.0;
  late final Ticker _ticker;
  final _t = ValueNotifier<double>(0);
  final _lit = List<double>.filled(n, -100);
  int _lastHit = -1;

  static double wireY(double u) {
    final s = (u * 3) % 1;
    return y0 + sag * 4 * s * (1 - s);
  }

  void _hit(Offset p, double width) {
    var best = -1;
    var bd = 22.0;
    for (var i = 0; i < n; i++) {
      final u = (i + .5) / n;
      final d = (Offset(u * width, wireY(u) + 7) - p).distance;
      if (d < bd) {
        bd = d;
        best = i;
      }
    }
    if (best >= 0 && best != _lastHit) {
      _lit[best] = _t.value; // lights in the order touched
      _lastHit = best;
      HapticFeedback.selectionClick();
    }
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) => _t.value = e.inMicroseconds / 1e6)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: (d) {
            _lastHit = -1;
            _hit(d.localPosition, box.maxWidth);
          },
          onPanUpdate: (d) => _hit(d.localPosition, box.maxWidth),
          onPanEnd: (_) => _lastHit = -1,
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size(box.maxWidth, widget.height),
              painter: _LightsPainter(_t, _lit),
            ),
          ),
        ),
      );
}

class _LightsPainter extends CustomPainter {
  _LightsPainter(this.t, this.lit) : super(repaint: t);
  final ValueNotifier<double> t;
  final List<double> lit;

  @override
  void paint(Canvas canvas, Size size) {
    const n = _FairyLightsState.n;
    final w = size.width, now = t.value;
    final wire = Path();
    for (var k = 0; k <= 300; k++) {
      final u = k / 300;
      final y = _FairyLightsState.wireY(u);
      final restart = k == 0 || (u * 3) % 1 < ((k - 1) / 300 * 3) % 1;
      restart ? wire.moveTo(u * w, y) : wire.lineTo(u * w, y);
    }
    canvas.drawPath(
        wire,
        Paint()
          ..color = const Color(0xFF3C463C)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2);
    for (var i = 0; i < n; i++) {
      final u = (i + .5) / n;
      final x = u * w, y = _FairyLightsState.wireY(u);
      final c = fairyBulbColors[i % fairyBulbColors.length];
      final tw = .5 + .5 * math.sin(now * (1.3 + (i % 4) * .35) * math.pi + i * 1.7);
      final boost = tappedBoost(now - lit[i]);
      var lvl = .35 + .45 * tw;
      lvl = lvl + (1 - lvl) * boost;
      final g = Offset(x, y + 8);
      final r = 9 + 10 * boost; // the glow grows when tapped
      canvas.drawCircle(
          g,
          r,
          Paint()
            ..shader = RadialGradient(colors: [
              c.withValues(alpha: (.55 * lvl + .35 * boost).clamp(0, 1)),
              c.withValues(alpha: 0),
            ]).createShader(Rect.fromCircle(center: g, radius: r)));
      canvas.drawRect(Rect.fromLTWH(x - 2.2, y - 1.5, 4.4, 3.8), Paint()..color = const Color(0xFF5A5A50)); // cap
      final glass = boost > .3
          ? Color.lerp(c, Colors.white, .35 * boost)!
          : Color.lerp(Colors.black, c, .55 + .45 * lvl)!;
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y + 7), width: 8.4, height: 11.2), Paint()..color = glass);
      canvas.drawOval(Rect.fromCenter(center: Offset(x - 1.5, y + 5.2), width: 1.8, height: 3.2),
          Paint()..color = Colors.white.withValues(alpha: .6 * lvl)); // shine
    }
  }

  @override
  bool shouldRepaint(_LightsPainter old) => false;
}
