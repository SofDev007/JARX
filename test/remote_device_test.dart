import 'package:Bloomee/services/remote_control.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.now().millisecondsSinceEpoch;

  RemoteDevice dev({bool playing = true, int at = 0, int offset = 0}) =>
      RemoteDevice.fromJson({
        'id': 'idb',
        'model': 'CPH2641',
        'name': "Didi's phone",
        'state': {
          'title': 'Kesariya',
          'playing': playing,
          'pos': 60000,
          'dur': 268000,
          'vol': 45,
          'at': at,
        },
      }, clockOffset: offset);

  test('reads name, model and volume', () {
    final d = dev(at: now);
    expect([d.name, d.model, d.vol, d.title], ["Didi's phone", 'CPH2641', 45, 'Kesariya']);
  });

  test('a playing song moves on from when it was reported', () {
    final d = dev(at: now - 10000);
    expect(d.position.inSeconds, inInclusiveRange(69, 71));
  });

  test('a paused song stays where it was', () {
    expect(dev(playing: false, at: now - 10000).position.inSeconds, 60);
  });

  test("the server's clock is put on this phone's clock", () {
    // The server runs 5 minutes ahead: its "now" is 5 minutes later.
    final d = dev(at: now + 300000 - 10000, offset: 300000);
    expect(d.position.inSeconds, inInclusiveRange(69, 71));
  });

  test('never past the end of the song', () {
    expect(dev(at: now - 3600000).position.inSeconds, 268);
  });

  test('no name: the model, then "Phone"', () {
    expect(RemoteDevice.fromJson({'id': 'x', 'model': 'RMX1971'}).name, 'RMX1971');
    expect(RemoteDevice.fromJson({'id': 'x'}).name, 'Phone');
  });
}
