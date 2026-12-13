import 'package:Bloomee/screens/widgets/boss_bell_glow.dart';
import 'package:Bloomee/services/inbox/boss_inbox.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('unseen = messages above the highest id already seen', () {
    expect(unseenIds(['3', '5', null, 'x', '2'], 0), [3, 5, 2]);
    expect(unseenIds(['3', '5', '2'], 3), [5]);
    expect(unseenIds(['3', '5'], 5), isEmpty);
    expect(unseenIds([], 0), isEmpty);
  });

  test('the bell is still most of the time, then swings and settles', () {
    expect(bellSwing(0), 0);
    expect(bellSwing(.8), 0);
    expect(bellSwing(1), closeTo(0, 1e-9));
    var most = 0.0;
    for (var t = .82; t < 1; t += .005) {
      most = most > bellSwing(t).abs() ? most : bellSwing(t).abs();
    }
    expect(most, greaterThan(.15), reason: 'it does shake');
    expect(most, lessThan(.4), reason: 'but only a little');
  });
}
