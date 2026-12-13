// The Birthday page of the Home card (home_card.dart): on the person's
// birthday it leads the card, with balloons and falling confetti. The button
// opens Jarvix, who greets them with a birthday wish (Saathi.greet).

import 'dart:math' as math;

import 'package:Bloomee/screens/screen/saathi_chat.dart';
import 'package:Bloomee/services/account/account.dart';
import 'package:Bloomee/services/birthday/birthday.dart';
import 'package:flutter/material.dart';

class BirthdayPage extends StatefulWidget {
  const BirthdayPage({super.key});

  @override
  State<BirthdayPage> createState() => _BirthdayPageState();
}

class _BirthdayPageState extends State<BirthdayPage> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = firstName(Account.instance.user?.name ?? '');
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFE385E), Color(0xFF7A1F5C)],
        ),
      ),
      child: Stack(children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(painter: _Confetti(_anim)),
          ),
        ),
        const Positioned(
          right: 14,
          top: 12,
          bottom: 8,
          child: AspectRatio(aspectRatio: .8, child: CustomPaint(painter: _Balloons())),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 22, 118, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Happy birthday, $name! 🎂',
                  style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(height: 2),
            const Text('Wishing you a year full of good music.',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Color(0xFFFFE3EA), fontSize: 13)),
            const Spacer(),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: const Color(0xFFB0244A),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => openSaathiChat(context),
              icon: const Icon(Icons.celebration_rounded),
              label: const Text('Jarvix has a wish', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _Confetti extends CustomPainter {
  _Confetti(this.t) : super(repaint: t);
  final Animation<double> t;
  static const _colors = [Color(0xFFFFC83C), Colors.white, Color(0xFF5AAAFF), Color(0xFF7CF0B0), Color(0xFFFFA0C0)];

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(11);
    for (var i = 0; i < 34; i++) {
      final x0 = r.nextDouble(), speed = .5 + r.nextDouble(), phase = r.nextDouble();
      final y = ((t.value * speed + phase) % 1) * (size.height + 20) - 10;
      final x = x0 * size.width + math.sin((t.value * 6 + phase) * math.pi) * 8;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate((t.value * 4 + phase) * math.pi * 2);
      canvas.drawRect(const Rect.fromLTWH(-3, -1.5, 6, 3),
          Paint()..color = _colors[i % _colors.length].withValues(alpha: .85));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => false;
}

class _Balloons extends CustomPainter {
  const _Balloons();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final string = Paint()
      ..color = Colors.white.withValues(alpha: .7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (final (cx, cy, c) in [
      (.30, .30, const Color(0xFFFFC83C)),
      (.68, .22, const Color(0xFF5AAAFF)),
      (.52, .46, Colors.white),
    ]) {
      final rx = w * .2, ry = w * .25;
      final centre = Offset(w * cx, h * cy);
      canvas.drawPath(
          Path()
            ..moveTo(centre.dx, centre.dy + ry)
            ..quadraticBezierTo(centre.dx - 6, h * .8, w * .5, h * .98),
          string);
      canvas.drawOval(Rect.fromCenter(center: centre, width: rx * 2, height: ry * 2), Paint()..color = c);
      canvas.drawOval(
          Rect.fromCenter(center: centre + Offset(-rx * .35, -ry * .4), width: rx * .4, height: ry * .5),
          Paint()..color = Colors.white.withValues(alpha: .35));
    }
  }

  @override
  bool shouldRepaint(_Balloons old) => false;
}
