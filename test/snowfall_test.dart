import 'dart:math';

import 'package:Bloomee/screens/widgets/snowfall.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('flakes stay on screen and move smoothly (no jumps between frames)', () {
    final flakes = makeFlakes(46, Random(24));
    const size = Size(400, 800);
    for (final f in flakes) {
      for (var t = 0.0; t < 120; t += 1 / 60) {
        final a = flakeAt(f, t, size), b = flakeAt(f, t + 1 / 60, size);
        expect(a.dx, inInclusiveRange(0, size.width));
        expect(a.dy, inInclusiveRange(-10, size.height + 10));
        // One 60 Hz frame: under 2 px, except when wrapping round an edge.
        final dy = (b.dy - a.dy).abs(), dx = (b.dx - a.dx).abs();
        expect(dy < 2 || dy > size.height, isTrue);
        expect(dx < 2 || dx > size.width - 4, isTrue);
      }
    }
    expect(flakes.map((f) => f.layer).toSet(), {0, 1, 2});
  });

  test('snow only on Home, the Library tab and Search while typing', () {
    expect(snowOnPath('/Explore', typing: false), isTrue);
    expect(snowOnPath('/Library', typing: false), isTrue);
    expect(snowOnPath('/Library/PlaylistView', typing: false), isFalse, reason: 'not inside a playlist');
    expect(snowOnPath('/Search', typing: true), isTrue);
    expect(snowOnPath('/Search', typing: false), isFalse, reason: 'not over the results');
    expect(snowOnPath('/Offline', typing: false), isFalse);
    expect(snowOnPath('/LocalMusic', typing: false), isFalse);
  });

  test('shake rules: one shake = tip 2, two = storm, more = more snow, 15 s cap, 3 s gap', () {
    final r = ShakeRules();
    expect(r.onShake(0), ShakeResult.single);
    expect(r.singleExpired(1.0), isFalse);
    expect(r.singleExpired(1.6), isTrue, reason: 'no second shake: tip 2');
    r.clearSingle();
    expect(r.onShake(10), ShakeResult.single);
    expect(r.onShake(10.8), ShakeResult.start);
    expect(r.tick(12), 1);
    // Shaking on: more snow; the storm lasts at most 15 s.
    var t = 11.2;
    for (; t < 10.8 + 15; t += .8) {
      expect(r.onShake(t), ShakeResult.more);
      expect(r.tick(t), 1);
    }
    expect(r.onShake(t), ShakeResult.none, reason: 'past 15 s: back to normal snow');
    expect(r.needGap, isTrue);
    r.tick(t + 1.6 + .1);
    expect(r.storming, isFalse, reason: 'faded out');
    // Still shaking (no 3 s break): nothing starts.
    expect(r.onShake(t + 1), ShakeResult.none);
    expect(r.onShake(t + 1.5), ShakeResult.none);
    r.tick(t + 5);
    expect(r.needGap, isFalse, reason: '3 s without shaking');
    expect(r.onShake(t + 5), ShakeResult.single);
    expect(r.onShake(t + 5.5), ShakeResult.start, reason: 'the same rules again');
  });

  test('the pile holds 5 s after the build-up following the last shake, then fades in 1.6 s', () {
    final r = ShakeRules();
    r.onShake(0);
    r.onShake(.5); // storm at 0.5
    expect(r.tick(.5 + 7.4), 1);
    expect(r.tick(.5 + 7.5 + .8), closeTo(.5, .01));
    expect(r.tick(.5 + 7.5 + 1.7), 0);
    expect(r.storming, isFalse);
  });

  test('storm flakes land on a ledge and the pile never passes 14 px', () {
    final s = SnowStorm()..addFlakes(800, 300);
    final ledge = {'card': const Rect.fromLTWH(10, 200, 280, 100)};
    for (var t = 0.0; t < 4; t += 1 / 60) {
      s.step(1 / 60, t, 800, ledge);
    }
    final pile = s.piles['card']!;
    expect(pile.reduce(max), greaterThan(5), reason: 'snow built up');
    expect(pile.reduce(max), lessThanOrEqualTo(SnowStorm.maxPile));
    expect(s.flakes.where((f) => f.y < 800).length, lessThan(800), reason: 'flakes landed or fell away');
  });
}
