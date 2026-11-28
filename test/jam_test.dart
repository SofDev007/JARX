import 'package:Bloomee/services/jam.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr/qr.dart';

void main() {
  test('the Jam code in a link or a scanned QR', () {
    expect(jamCodeIn('https://jarx.jarx-backend.workers.dev/j/K7Q2PX'), 'K7Q2PX');
    expect(jamCodeIn('jarx://jam/k7q2px'), 'K7Q2PX');
    expect(jamCodeIn('Join my Jam on JARX: https://x.dev/j/AB23CD now'), 'AB23CD');
    expect(jamCodeIn('https://youtube.com/watch?v=abc'), isNull);
    expect(jamCodeIn('https://x.dev/j/K7Q'), isNull, reason: 'too short');
  });

  test("the room's song position, on this phone's clock", () {
    const now = 1000000;
    final playing = {'playing': true, 'pos': 60000, 'at': now - 5000};
    expect(JamSession.roomPosition(playing, now, 0), 65000);
    // The server's clock runs 2 s ahead of this phone's.
    final ahead = {'playing': true, 'pos': 60000, 'at': now + 2000 - 5000};
    expect(JamSession.roomPosition(ahead, now, 2000), 65000);
    final paused = {'playing': false, 'pos': 60000, 'at': now - 5000};
    expect(JamSession.roomPosition(paused, now, 0), 60000);
  });

  test('the QR of a Jam link can be drawn (with room for the logo)', () {
    final qr = QrImage(QrCode.fromData(
        data: 'https://jarx.jarx-backend.workers.dev/j/K7Q2PX',
        errorCorrectLevel: QrErrorCorrectLevel.H));
    expect(qr.moduleCount, greaterThanOrEqualTo(25));
    expect(qr.isDark(0, 0), isTrue, reason: 'finder square in the corner');
  });
}
