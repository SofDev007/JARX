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
}
