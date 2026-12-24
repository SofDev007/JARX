import 'package:Bloomee/screens/screen/home_views/mom_home.dart';
import 'package:Bloomee/services/mom_plays.dart';
import 'package:Bloomee/services/voice_search.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('greeting by the hour', () {
    expect([for (final h in [4, 5, 11, 12, 16, 17, 20, 21, 23, 0]) momGreeting(h)], [
      'Good night', 'Good morning', 'Good morning', 'Good afternoon', 'Good afternoon',
      'Good evening', 'Good evening', 'Good night', 'Good night', 'Good night',
    ]);
  });

  test('recent plays weigh more', () {
    const now = 100 * 86400, day = 86400;
    final plays = {
      'old': [for (var i = 0; i < 4; i++) now - 90 * day], // 4 x 0.35 = 1.4
      'new': [now - day, now - 2 * day], // 2
      'one': [now - 3 * day], // 1
    };
    expect(rankPlays(plays, now), ['new', 'old', 'one']);
  });

  test('YouTube id from a song id', () {
    expect(youTubeIdOf('content-resolver.bloomfactory.ytmusic::y2fgw1Oqz28'), 'y2fgw1Oqz28');
    expect(youTubeIdOf('content-resolver.bloomfactory.ytvideo::Vabo2KVaEwA'), 'Vabo2KVaEwA');
    expect(youTubeIdOf('content-resolver.bloomfactory.jiosaavn::abc'), isNull);
  });

  test('voice words', () {
    expect(usableWords('lag jaa gale'), isTrue);
    expect(usableWords('लग जा गले'), isTrue);
    expect(usableWords(''), isFalse);
    expect(usableWords(' . '), isFalse);
    expect(usableWords(null), isFalse);
  });

  test('Hindi words in Latin letters for search', () {
    for (final (hi, want) in [
      ('मेरे सपनों की रानी', 'mere sapnon ki rani'),
      ('लग जा गले', 'lag ja gale'),
      ('किशोर कुमार', 'kishor kumar'),
      ('ज़िंदगी', 'zindagi'),
    ]) {
      expect(romanize(hi), want);
    }
    expect(romanize('lag jaa gale'), 'lag jaa gale');
  });
}
