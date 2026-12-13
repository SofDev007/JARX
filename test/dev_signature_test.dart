import 'package:Bloomee/screens/widgets/dev_signature.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('path parser: relative moves, lines, curves and implicit repeats', () {
    final p = parseSigPath('m10 20l5 0 5 0q5 5 10 0z');
    final b = p.getBounds();
    expect(b.left, 10);
    expect(b.right, closeTo(30, 0.01));
    expect(b.top, closeTo(20, 0.01));
  });

  test('the signature lays out every letter with strokes, left to right', () {
    final sig = SigLayout('Arnav Jaiswal');
    expect(sig.letters.length, 12); // the space has no ink
    expect(sig.total, greaterThan(1000));
    expect(sig.box.width, greaterThan(sig.box.height));
    for (final l in sig.letters) {
      expect(l.outline.getBounds().isEmpty, isFalse);
    }
    final xs = [for (final l in sig.letters) l.outline.getBounds().center.dx];
    expect(xs.first, lessThan(xs.last));
  });

  test('an unknown character is skipped, not a crash', () {
    expect(SigLayout('A#').letters.length, 1);
    expect(SigLayout('').box, Rect.zero);
  });
}
