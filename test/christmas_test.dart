import 'package:Bloomee/screens/widgets/christmas/christmas_card.dart';
import 'package:Bloomee/screens/widgets/christmas/fairy_lights.dart';
import 'package:Bloomee/screens/widgets/christmas/gift.dart';
import 'package:Bloomee/screens/widgets/christmas/home_card.dart';
import 'package:Bloomee/screens/widgets/christmas/new_year.dart';
import 'package:Bloomee/services/ai/saathi.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the Christmas card follows the calendar (owner, 13 Dec 2026)', () {
    String title(DateTime d) => christmasCardText(d).title;
    expect(title(DateTime(2026, 12, 13)), 'Christmas in 12 days');
    expect(title(DateTime(2026, 12, 14)), 'Christmas in 11 days', reason: 'one less every day');
    expect(title(DateTime(2026, 12, 23)), 'Christmas in 2 days');
    for (final d in [24, 25, 26]) {
      expect(title(DateTime(2026, 12, d)), 'Merry Christmas');
      expect(christmasCardText(DateTime(2026, 12, d)).button, 'Christmas Mix');
    }
    expect(title(DateTime(2026, 12, 27)), '2027 in 5 days');
    expect(title(DateTime(2026, 12, 30)), '2027 in 2 days');
    expect(title(DateTime(2027, 12, 27)), '2028 in 5 days', reason: 'the year is never hard-coded');
    expect(title(DateTime(2026, 12, 31)), 'Last night of 2026');
    expect(title(DateTime(2027, 1, 1)), 'Happy New Year!');
    expect(title(DateTime(2027, 1, 2)), 'Happy New Year 2027');
    expect(title(DateTime(2027, 3, 9)), 'Happy New Year 2027', reason: 'until the switch is turned off');
    expect(christmasCardText(DateTime(2027, 1, 2)).button, 'New Year Mix');
  });

  test('the Home card: Rewind first until 26 Dec, then New Year; the switch can force it', () {
    List<HomePage> pages(DateTime now, {String order = 'auto', bool rewind = true, bool christmas = true}) =>
        homeCardPages(rewind: rewind, christmas: christmas, order: order, now: now);
    expect(pages(DateTime(2026, 12, 20)), [HomePage.rewind, HomePage.christmas]);
    expect(pages(DateTime(2026, 12, 26)), [HomePage.rewind, HomePage.christmas]);
    expect(pages(DateTime(2026, 12, 27)), [HomePage.christmas, HomePage.rewind]);
    expect(pages(DateTime(2027, 1, 3)), [HomePage.christmas, HomePage.rewind]);
    expect(pages(DateTime(2026, 12, 20), order: 'christmas'), [HomePage.christmas, HomePage.rewind]);
    expect(pages(DateTime(2026, 12, 30), order: 'rewind'), [HomePage.rewind, HomePage.christmas]);
    expect(pages(DateTime(2026, 12, 20), rewind: false), [HomePage.christmas]);
    expect(pages(DateTime(2026, 12, 20), christmas: false), [HomePage.rewind]);
    expect(pages(DateTime(2026, 12, 20), rewind: false, christmas: false), isEmpty);
  });

  test('fairy lights: a tapped bulb is bright for 2 s, then fades slowly', () {
    expect(tappedBoost(-1), 0);
    expect(tappedBoost(0), 1);
    expect(tappedBoost(1.99), 1);
    expect(tappedBoost(2.75), closeTo(.5, .01));
    expect(tappedBoost(3.5), 0);
    for (var t = 2.0; t < 3.5; t += .01) {
      expect(tappedBoost(t + .01), lessThanOrEqualTo(tappedBoost(t)));
      expect((tappedBoost(t + 1 / 60) - tappedBoost(t)).abs(), lessThan(.05), reason: 'smooth');
    }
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
}
