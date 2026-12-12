// Christmas (admin switch "Christmas"): the Home card. Before the 24th it
// counts down, on 24-26 Dec it says Merry Christmas, on 31 Dec and 1 Jan
// it's about the New Year. "Christmas Mix" asks Jarvix for one. A long press
// shows the New Year countdown (to check it before the 31st).

import 'dart:math' as math;

import 'package:Bloomee/screens/screen/saathi_chat.dart';
import 'package:Bloomee/screens/widgets/christmas/new_year.dart';
import 'package:Bloomee/services/ai/saathi.dart';
import 'package:Bloomee/services/rewind/rewind_flag.dart';
import 'package:flutter/material.dart';

/// What the "Christmas Mix" button and chip ask Jarvix.
const christmasMixAsk =
    'Make me a Christmas mix: Christmas classics plus festive and winter songs that fit my taste';

/// Whether [now] is in the Christmas season the card and chips use.
bool christmasSeason(DateTime now) =>
    now.month == 12 || (now.month == 1 && now.day <= 1);

/// The card's title and line for [now].
({String title, String line}) christmasCardText(DateTime now) {
  if (now.month == 1) return (title: 'Happy New Year!', line: 'Start ${now.year} with a fresh mix.');
  if (now.day == 31) return (title: 'Last night of ${now.year}', line: 'A party mix to see the year out?');
  if (now.day >= 24 && now.day <= 26) {
    return (title: 'Merry Christmas', line: 'Your Christmas Mix is one tap away.');
  }
  if (now.day < 24) {
    final days = 25 - now.day;
    return (title: 'Christmas in $days ${days == 1 ? 'day' : 'days'}', line: 'Jarvix can make you a Christmas Mix.');
  }
  return (title: 'Still Christmas week', line: 'One more Christmas Mix?');
}

class ChristmasCard extends StatelessWidget {
  const ChristmasCard({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: RewindFlag.christmas,
        builder: (context, on, _) {
          final now = DateTime.now();
          if (!on || !christmasSeason(now)) return const SizedBox.shrink();
          final text = christmasCardText(now);
          return Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: GestureDetector(
              onLongPress: () => openNewYearCountdown(context, preview: true),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: Container(
                  height: 132,
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF8E1428), Color(0xFF4A0A16)],
                    ),
                  ),
                  child: Stack(children: [
                    const Positioned.fill(child: CustomPaint(painter: _Lights())),
                    const Positioned(right: 18, top: 20, bottom: 12, child: AspectRatio(aspectRatio: .7, child: CustomPaint(painter: _Tree()))),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 22, 120, 12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(text.title,
                              style: const TextStyle(color: Color(0xFFFFF0E1), fontSize: 26, fontWeight: FontWeight.w900)),
                        ),
                        const SizedBox(height: 2),
                        Text(text.line,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Color(0xFFFFD9CF), fontSize: 13)),
                        const Spacer(),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFFFF0E1),
                            foregroundColor: const Color(0xFF8E1428),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => askChristmasMix(context),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Christmas Mix', style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          );
        },
      );
}

/// Opens Jarvix and asks for the Christmas Mix.
Future<void> askChristmasMix(BuildContext context) async {
  final chat = openSaathiChat(context);
  await Saathi.instance.load();
  if (Saathi.instance.state.consent && !Saathi.instance.thinking.value) {
    await Saathi.instance.send(christmasMixAsk);
  }
  await chat;
}

/// Fairy lights along the top edge (still: nothing that costs battery).
class _Lights extends CustomPainter {
  const _Lights();
  static const _colors = [Color(0xFFFFC83C), Color(0xFF5AAAFF), Color(0xFF50DC78), Color(0xFFFF6B8A)];
  @override
  void paint(Canvas canvas, Size size) {
    final wire = Paint()
      ..color = const Color(0xFF2A1A12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    final path = Path()..moveTo(0, 6);
    const n = 14;
    for (var i = 0; i < n; i++) {
      final x0 = size.width * i / n, x1 = size.width * (i + 1) / n;
      path.quadraticBezierTo((x0 + x1) / 2, 16, x1, 6);
    }
    canvas.drawPath(path, wire);
    for (var i = 0; i < n; i++) {
      final x = size.width * (i + .5) / n;
      final c = _colors[i % _colors.length];
      canvas.drawCircle(Offset(x, 13), 6, Paint()..color = c.withValues(alpha: .35)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      canvas.drawCircle(Offset(x, 13), 3.2, Paint()..color = c);
    }
  }

  @override
  bool shouldRepaint(_Lights old) => false;
}

class _Tree extends CustomPainter {
  const _Tree();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final green = Paint()..color = const Color(0xFF208C5A);
    for (final (top, span) in [(0.10, .55), (0.30, .78), (0.50, 1.0)]) {
      canvas.drawPath(
          Path()
            ..moveTo(w / 2, h * top)
            ..lineTo(w / 2 - w * span / 2, h * (top + .35))
            ..lineTo(w / 2 + w * span / 2, h * (top + .35))
            ..close(),
          green);
    }
    canvas.drawRect(Rect.fromLTWH(w * .44, h * .85, w * .12, h * .13), Paint()..color = const Color(0xFF6E4628));
    final r = math.Random(7);
    const balls = [Color(0xFFFFC83C), Color(0xFFD62839), Color(0xFF5AAAFF), Colors.white];
    for (var i = 0; i < 9; i++) {
      final y = h * (.28 + r.nextDouble() * .52);
      final span = (y / h - .1) * w * .45;
      canvas.drawCircle(Offset(w / 2 + (r.nextDouble() * 2 - 1) * span, y), w * .045, Paint()..color = balls[i % 4]);
    }
    final s = w * .1;
    canvas.drawPath(
        Path()
          ..addPolygon([
            for (var i = 0; i < 10; i++)
              Offset(w / 2 + s * (i.isEven ? 1 : .45) * math.cos(-math.pi / 2 + i * math.pi / 5),
                  h * .1 + s * (i.isEven ? 1 : .45) * math.sin(-math.pi / 2 + i * math.pi / 5))
          ], true),
        Paint()..color = const Color(0xFFFFC83C));
  }

  @override
  bool shouldRepaint(_Tree old) => false;
}
