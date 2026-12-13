// Christmas (admin switch "Christmas"): the Christmas / New Year page of the
// Home card (home_card.dart slides it with Rewind). Its words follow the
// calendar (christmasCardText); it stays until the owner turns the switch
// off. A long press shows the New Year countdown (to check it before the 31st).

import 'package:Bloomee/screens/screen/saathi_chat.dart';
import 'package:Bloomee/screens/widgets/christmas/new_year.dart';
import 'package:Bloomee/services/ai/saathi.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;

/// What the "Christmas Mix" button and chip ask Jarvix.
const christmasMixAsk =
    'Make me a Christmas mix: Christmas classics plus festive and winter songs that fit my taste';

/// What the "New Year Mix" button asks Jarvix.
const newYearMixAsk =
    'Make me a New Year mix: party anthems and feel-good songs to welcome the new year, that fit my taste';

/// Whether [now] is in the Christmas season (Jarvix's chips use it).
bool christmasSeason(DateTime now) =>
    now.month == 12 || (now.month == 1 && now.day <= 1);

/// Whole days from [now] to [day] (both counted from midnight).
int _daysTo(DateTime now, DateTime day) =>
    DateTime.utc(day.year, day.month, day.day)
        .difference(DateTime.utc(now.year, now.month, now.day))
        .inDays;

/// The card's words for [now] (agreed with the owner, 13 Dec 2026):
/// before 24 Dec "Christmas in N days", 24-26 "Merry Christmas",
/// 27-30 "<next year> in N days", 31 "Last night of <year>",
/// 1 Jan "Happy New Year!", after that "Happy New Year <year>" until the
/// switch is turned off. [newYear]: the New Year Mix instead of Christmas.
({String title, String line, String button, bool newYear}) christmasCardText(DateTime now) {
  const xmas = 'Christmas Mix', ny = 'New Year Mix';
  if (now.month == 12) {
    final d = now.day;
    if (d < 24) {
      final days = 25 - d;
      return (title: 'Christmas in $days ${days == 1 ? 'day' : 'days'}', line: 'Jarvix can make you a Christmas Mix.', button: xmas, newYear: false);
    }
    if (d <= 26) return (title: 'Merry Christmas', line: 'Your Christmas Mix is one tap away.', button: xmas, newYear: false);
    if (d <= 30) {
      final days = _daysTo(now, DateTime(now.year + 1));
      return (title: '${now.year + 1} in $days ${days == 1 ? 'day' : 'days'}', line: 'Jarvix can make you a New Year Mix.', button: ny, newYear: true);
    }
    return (title: 'Last night of ${now.year}', line: 'A party mix to see the year out?', button: ny, newYear: true);
  }
  if (now.month == 1 && now.day == 1) {
    return (title: 'Happy New Year!', line: 'Start ${now.year} with a fresh mix.', button: ny, newYear: true);
  }
  if (now.month == 11) {
    final days = _daysTo(now, DateTime(now.year, 12, 25));
    return (title: 'Christmas in $days days', line: 'Jarvix can make you a Christmas Mix.', button: xmas, newYear: false);
  }
  return (title: 'Happy New Year ${now.year}', line: 'Your New Year Mix is one tap away.', button: ny, newYear: true);
}

/// The Christmas / New Year page (fills the card; the card gives the size).
class ChristmasPage extends StatelessWidget {
  const ChristmasPage({super.key});

  @override
  Widget build(BuildContext context) {
    final text = christmasCardText(DateTime.now());
    return GestureDetector(
      onLongPress: () => openNewYearCountdown(context, preview: true),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: text.newYear
                ? const [Color(0xFF2A1450), Color(0xFF120A24)]
                : const [Color(0xFF8E1428), Color(0xFF4A0A16)],
          ),
        ),
        child: Stack(children: [
          Positioned(
            right: 18,
            top: 18,
            bottom: 10,
            child: AspectRatio(
              aspectRatio: .7,
              child: CustomPaint(painter: text.newYear ? FireworksPainter(3.0) : const _Tree()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 22, 118, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(text.title,
                    style: const TextStyle(color: Color(0xFFFFF0E1), fontSize: 24, fontWeight: FontWeight.w900)),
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
                  foregroundColor: text.newYear ? const Color(0xFF2A1450) : const Color(0xFF8E1428),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => askMix(context, text.newYear ? newYearMixAsk : christmasMixAsk),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(text.button, style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Opens Jarvix and asks for the Christmas Mix.
Future<void> askChristmasMix(BuildContext context) => askMix(context, christmasMixAsk);

/// Opens Jarvix and asks [ask].
Future<void> askMix(BuildContext context, String ask) async {
  final chat = openSaathiChat(context);
  await Saathi.instance.load();
  if (Saathi.instance.state.consent && !Saathi.instance.thinking.value) {
    await Saathi.instance.send(ask);
  }
  await chat;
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
