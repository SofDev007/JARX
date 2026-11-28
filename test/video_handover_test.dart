// Going into or out of full screen hands the same video over (no reload);
// a video nobody takes is thrown away.

import 'package:Bloomee/screens/widgets/player_video.dart';
import 'package:Bloomee/services/player/video_streams.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:video_player/video_player.dart';

VideoNow _video() => VideoNow(
    VideoPlayerController.networkUrl(Uri.parse('https://example.com/v')),
    const VideoSource([], []),
    0,
    (_) {});

void main() {
  testWidgets('the same song picks the video up once', (tester) async {
    final now = _video();
    PlayerVideo.putDown('song-a', now);
    expect(PlayerVideo.pickUp('song-b'), isNull);
    expect(PlayerVideo.pickUp('song-a'), same(now));
    expect(PlayerVideo.pickUp('song-a'), isNull);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('a video nobody takes is dropped', (tester) async {
    final now = _video();
    PlayerVideo.current.value = now;
    PlayerVideo.putDown('song-a', now);
    await tester.pump(const Duration(seconds: 3));
    expect(PlayerVideo.pickUp('song-a'), isNull);
    expect(PlayerVideo.current.value, isNull);
  });
}
