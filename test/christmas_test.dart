import 'dart:math';

import 'package:Bloomee/screens/widgets/christmas/christmas_card.dart';
import 'package:Bloomee/screens/widgets/christmas/gift.dart';
import 'package:Bloomee/screens/widgets/christmas/new_year.dart';
import 'package:Bloomee/screens/widgets/snowfall.dart';
import 'package:Bloomee/services/ai/saathi.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the Christmas card follows the calendar', () {
    expect(christmasCardText(DateTime(2026, 12, 13)).title, 'Christmas in 12 days');
    expect(christmasCardText(DateTime(2026, 12, 24)).title, 'Merry Christmas');
    expect(christmasCardText(DateTime(2026, 12, 25)).title, 'Merry Christmas');
    expect(christmasCardText(DateTime(2026, 12, 31)).title, 'Last night of 2026');
    expect(christmasCardText(DateTime(2027, 1, 1)).title, 'Happy New Year!');
    expect(christmasSeason(DateTime(2027, 1, 2)), isFalse);
    expect(christmasSeason(DateTime(2026, 11, 30)), isFalse);
  });

  test('Jarvix greets for the season, and only then', () {
    expect(Saathi.festiveGreeting(DateTime(2026, 12, 25)), contains('Merry Christmas'));
    expect(Saathi.festiveGreeting(DateTime(2026, 12, 20)), contains('5 days away'));
    expect(Saathi.festiveGreeting(DateTime(2026, 12, 31)), contains('Last night of 2026'));
    expect(Saathi.festiveGreeting(DateTime(2027, 1, 1)), contains('Happy New Year'));
    expect(Saathi.festiveGreeting(DateTime(2027, 1, 5)), isNull);
  });

  test('gift links', () {
    expect(giftIdIn('🎁 Tap to unwrap it: https://jarx.jarx-backend.workers.dev/g/AbCdEf2345'), 'AbCdEf2345');
    expect(giftIdIn('jarx://gift/AbCdEf2345'), 'AbCdEf2345');
    expect(giftIdIn('https://jarx.jarx-backend.workers.dev/j/K7Q2PX'), isNull, reason: 'a Jam link');
  });

  test('the New Year countdown opens at 11:59 pm on 31 Dec only', () {
    expect(inCountdown(DateTime(2026, 12, 31, 23, 58, 59)), isFalse);
    expect(inCountdown(DateTime(2026, 12, 31, 23, 59, 0)), isTrue);
    expect(inCountdown(DateTime(2027, 1, 1, 0, 0, 30)), isTrue, reason: 'opened just after midnight');
    expect(inCountdown(DateTime(2027, 1, 1, 0, 1, 1)), isFalse);
    expect(FireworksPainter.bursts(-11), isEmpty);
    expect(FireworksPainter.bursts(-9.5), isNotEmpty);
    expect(FireworksPainter.bursts(5).length, greaterThan(FireworksPainter.bursts(-5).length),
        reason: 'busier after midnight');
  });

  test('the shake swirl goes up, comes down smoothly and fades out', () {
    final f = makeBurst(30, Random(5));
    const size = Size(360, 700);
    for (final b in f) {
      final start = burstAt(b, 0, size).at, top = burstAt(b, .9, size).at;
      expect(top.dy, lessThan(start.dy), reason: 'thrown up');
      expect(burstAt(b, 3.5, size).at.dy, greaterThan(top.dy), reason: 'then drifts down');
      for (var t = 0.0; t < burstSeconds; t += 1 / 60) {
        final a = burstAt(b, t, size).at, c = burstAt(b, t + 1 / 60, size).at;
        final dx = (c.dx - a.dx).abs();
        expect((c.dy - a.dy).abs(), lessThan(25), reason: 'no jumps');
        expect(dx < 8 || dx > size.width - 8, isTrue);
      }
      expect(burstAt(b, burstSeconds, size).alpha, 0);
      expect(burstAt(b, 1, size).alpha, 1);
    }
  });
}
