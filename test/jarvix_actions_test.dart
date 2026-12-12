import 'package:Bloomee/services/ai/jarvix_actions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('player commands are done on the phone', () {
    expect(quickCommand('Pause'), {'do': 'pause'});
    expect(quickCommand('please pause the music!'), {'do': 'pause'});
    expect(quickCommand('agla gaana'), {'do': 'next'});
    expect(quickCommand('pichla gaana'), {'do': 'previous'});
    expect(quickCommand('volume 40'), {'do': 'volume', 'percent': 40});
    expect(quickCommand('set volume to 140%'), {'do': 'volume', 'percent': 100});
    expect(quickCommand('sleep in 30 min'), {'do': 'sleep', 'minutes': 30});
    expect(quickCommand('cancel sleep timer'), {'do': 'sleep', 'minutes': 0});
    expect(quickCommand('repeat this song'), {'do': 'repeat', 'mode': 'one'});
    expect(quickCommand('shuffle off'), {'do': 'shuffle', 'on': false});
    expect(quickCommand('lyrics'), {'do': 'open', 'screen': 'lyrics'});
  });

  test('anything more goes to the AI', () {
    for (final t in [
      'play Kesariya',
      'pause and play something sad',
      'why did you stop',
      'stop being boring',
      'next level songs',
      'i love this',
    ]) {
      expect(quickCommand(t), isNull, reason: t);
    }
  });

  test('AI actions: plain values only, at most 4', () {
    expect(
        actionsOf([
          {'do': 'volume', 'percent': 40, 'junk': {'x': 1}},
          'pause',
          {'no': 'do'},
          {'do': 'next'},
          {'do': 'like'},
          {'do': 'pause'},
          {'do': 'resume'},
        ]),
        [
          {'do': 'volume', 'percent': 40},
          {'do': 'next'},
          {'do': 'like'},
          {'do': 'pause'},
        ]);
    expect(actionsOf(null), isEmpty);
  });

  test('done lines', () {
    expect(doneLine({'do': 'sleep', 'minutes': 30}), 'Music stops in 30 minutes. 😴');
    expect(doneLine({'do': 'volume', 'percent': 40}), 'Volume at 40%. 🔊');
  });
}
