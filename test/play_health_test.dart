import 'package:Bloomee/services/player/play_health.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hourly counts per source and version, finished hours only', () {
    final counts = <int, Map<String, ({int played, int failed, Map<String, int> kinds})>>{};
    final h1 = DateTime(2026, 12, 12, 10, 5), h2 = DateTime(2026, 12, 12, 11, 40);
    addCount(counts, h1, 'ytmusic', '7');
    addCount(counts, h1, 'ytmusic', '7', failedKind: 'http403');
    addCount(counts, h1, 'ytmusic', '7', failedKind: 'http403');
    addCount(counts, h1, 'jiosaavn', '4');
    addCount(counts, h2, 'ytmusic', '7');
    final out = finishedHours(counts, h2);
    expect(out.length, 1, reason: 'the current hour waits');
    // Whole UTC hours (India's are half past).
    expect(out.first['hour'], h1.millisecondsSinceEpoch ~/ 3600000 * 3600000);
    expect(out.first['sources'], [
      {'source': 'ytmusic', 'version': '7', 'played': 1, 'failed': 2, 'kinds': {'http403': 2}},
      {'source': 'jiosaavn', 'version': '4', 'played': 1, 'failed': 0},
    ]);
  });

  test('failure kinds carry no details', () {
    expect(failureKind(Exception('HTTP 403 Forbidden for https://x')), 'http403');
    expect(failureKind('Network timeout'), 'timeout');
    expect(failureKind('Sign in to confirm you are not a bot'), 'bot_check');
    expect(failureKind('No streams returned for "Kesariya"'), 'no_stream');
    expect(failureKind('stream broke: weird'), 'stream_broke');
    expect(failureKind('something else'), 'other');
  });
}
