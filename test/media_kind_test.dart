import 'package:Bloomee/services/media_kind.dart';
import 'package:Bloomee/services/player/listening_time.dart';
import 'package:flutter_test/flutter_test.dart';

const yt = 'content-resolver.bloomfactory.ytvideo';
const ytm = 'content-resolver.bloomfactory.ytmusic';

MediaKind kind(String id, String title, String channel, int seconds,
        [String? category]) =>
    MediaKinds.kindOf(
        id: id,
        title: title,
        channel: channel,
        seconds: seconds,
        category: category);

void main() {
  test('YouTube Music and JioSaavn are songs, unless far too long', () {
    expect(kind('$ytm::a', 'Kesariya', 'Arijit Singh', 268), MediaKind.song);
    expect(kind('$ytm::b', 'Podcast ep 4', 'Someone', 3600), MediaKind.video);
  });

  test("YouTube's category decides when known", () {
    expect(kind('$yt::a', 'ANDHA PYAAR SCAM', 'Vivek Samtani', 300, 'Comedy'),
        MediaKind.video);
    expect(kind('$yt::b', 'Kesariya - Brahmastra', 'Sony Music India', 172,
        'Music'), MediaKind.song);
  });

  test('without it: length, title and channel', () {
    expect(kind('$yt::a', 'Indian Weddings – Stand-up', 'Vivek Samtani', 3735),
        MediaKind.video);
    expect(kind('$yt::b', 'Gym Bros | Crowd Work', 'Vivek Samtani', 300),
        MediaKind.video);
    expect(kind('$yt::c', 'Tum Hi Ho – Lyrical | Aashiqui 2', 'T-Series', 262),
        MediaKind.song);
    expect(kind('$yt::d', 'Apna Bana Le (Official Video)', 'Someone', 211),
        MediaKind.song);
    expect(kind('$yt::e', 'Mitwa', 'Shankar Mahadevan - Topic', 380),
        MediaKind.song);
  });

  test('Your corner: a video never counts as music', () {
    final s = ListeningStats(DateTime(2026, 11), 0, {});
    s.count('$ytm::k', 'Kesariya', 'Arijit Singh', 240000, 1);
    s.count('$yt::v', 'Indian Weddings', 'Vivek Samtani', 3600000, 1,
        video: true);
    expect(s.topArtists(5).map((a) => a.name), ['Arijit Singh']);
    expect(s.totalMs, 240000);
    expect(s.topVideos(5).single.title, 'Indian Weddings');
    expect(s.videoMs, 3600000);
  });

  test('videos counted as songs before are moved out', () {
    final s = ListeningStats(DateTime(2026, 11), 3840000, {
      'arijit singh': (name: 'Arijit Singh', ms: 240000),
      'vivek samtani': (name: 'Vivek Samtani', ms: 3600000),
    }, {
      '$ytm::k': (title: 'Kesariya', artist: 'Arijit Singh', plays: 1, ms: 240000),
      '$yt::v': (title: 'Indian Weddings', artist: 'Vivek Samtani', plays: 1, ms: 3600000),
    });
    s.separateVideos();
    expect(s.topArtists(5).map((a) => a.name), ['Arijit Singh']);
    expect(s.totalMs, 240000);
    expect(s.songs.keys, ['$ytm::k']);
    expect(s.topVideos(5).single.ms, 3600000);
  });

  test('saved and read back (and from another phone)', () {
    final s = ListeningStats(DateTime(2026, 11), 0, {});
    s.countNow(DateTime(2026, 11, 29), '$yt::v', 'Gym Bros', 'Vivek Samtani',
        60000, 1, video: true);
    final back = ListeningStats.fromJson(s.toJson());
    expect(back.months['2026-11']!.topVideos(1).single.title, 'Gym Bros');
    final all = ListeningStats(DateTime(2026, 11), 0, {})..add(back);
    expect(all.videoMs, 60000);
  });
}
