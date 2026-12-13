// Christmas (admin switch "Christmas"): a Santa hat for Jarvix and the JARX
// logo. One painter, drawn on top of whatever wears it.

import 'dart:math' as math;

import 'package:Bloomee/services/rewind/rewind_flag.dart';
import 'package:flutter/material.dart';

const _red = Color(0xFFD62839), _shade = Color(0xFFA81C30), _fur = Color(0xFFFAFAFC);

/// A Santa hat whose brim is centred on [base], [width] wide, leaning by
/// [tilt] radians (negative: tip to the right).
void paintSantaHat(Canvas c, Offset base, double width, {double tilt = -0.35}) {
  c.save();
  c.translate(base.dx, base.dy);
  c.rotate(-tilt * 0.5);
  final w = width, h = width * 0.95;
  final tip = Offset(w * 0.42, -h);
  final cone = Path()
    ..moveTo(-w / 2, 0)
    ..quadraticBezierTo(-w * 0.1, -h * 0.9, tip.dx, tip.dy)
    ..quadraticBezierTo(w * 0.25, -h * 0.45, w / 2, 0)
    ..close();
  c.drawPath(cone, Paint()..color = _red);
  c.drawPath(
      Path()
        ..moveTo(-w / 2 + w * 0.08, -w * 0.02)
        ..quadraticBezierTo(-w * 0.12, -h * 0.75, tip.dx, tip.dy)
        ..quadraticBezierTo(-w * 0.02, -h * 0.5, -w * 0.05, -w * 0.02)
        ..close(),
      Paint()..color = _shade);
  final fur = Paint()..color = _fur;
  c.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(0, -w * 0.02), width: w * 1.12, height: w * 0.26),
          Radius.circular(w * 0.13)),
      fur);
  c.drawCircle(tip, w * 0.13, fur);
  c.restore();
}

/// The hat as a widget ([size] wide), for overlays.
class SantaHat extends StatelessWidget {
  const SantaHat({super.key, this.size = 30, this.tilt = -0.35});
  final double size;
  final double tilt;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(
          size: Size(size * 1.2, size * 1.1),
          painter: _HatPainter(tilt),
        ),
      );
}

class _HatPainter extends CustomPainter {
  _HatPainter(this.tilt);
  final double tilt;
  @override
  void paint(Canvas canvas, Size size) => paintSantaHat(
      canvas, Offset(size.width * 0.45, size.height * 0.92), size.width / 1.2,
      tilt: tilt);
  @override
  bool shouldRepaint(_HatPainter old) => old.tilt != tilt;
}

/// [child] with a Santa hat on its top-right corner while Christmas is on.
class WithSantaHat extends StatelessWidget {
  const WithSantaHat({super.key, required this.child, this.size = 22});
  final Widget child;
  final double size;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: RewindFlag.christmas,
        builder: (context, on, _) => on
            ? Stack(clipBehavior: Clip.none, children: [
                child,
                Positioned(
                  right: -size * 0.45,
                  top: -size * 0.75,
                  child: Transform.rotate(angle: math.pi / 14, child: SantaHat(size: size)),
                ),
              ])
            : child,
      );
}
