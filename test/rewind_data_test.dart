import 'package:Bloomee/services/player/listening_time.dart';
import 'package:Bloomee/services/recommendations/song_card.dart';
import 'package:Bloomee/services/rewind/rewind_data.dart';
import 'package:Bloomee/services/rewind/rewind_flag.dart';
import 'package:Bloomee/src/rust/api/plugin/models.dart';
import 'package:flutter_test/flutter_test.dart';

Track _t(String id, String artist, {int ms = 200000}) => Track(
      id: id,
      title: 'Song $id',
      artists: [ArtistSummary(id: artist, name: artist)],
      thumbnail: Artwork(url: 'https://x/$id.jpg', layout: ImageLayout.square),
      isExplicit: false,
      durationMs: BigInt.from(ms),
    );

void main() {
  final a = _t('a', 'Arijit'), b = _t('b', 'Arijit'), c = _t('c', 'Diljit');
  final d = _t('d', 'Pritam'), e = _t('e', 'AP Dhillon');
  List<Play> at(Track t, DateTime when, int n) =>
      [for (var i = 0; i < n; i++) (at: when.add(Duration(minutes: i * 4)), track: t)];

  final plays = [
    ...at(a, DateTime(2026, 3, 10, 23), 6), // 6 in one night
    ...at(a, DateTime(2026, 11, 20, 22), 4),
    ...at(b, DateTime(2026, 3, 11, 9), 3),
    ...at(c, DateTime(2026, 11, 21, 23), 5),
    ...at(d, DateTime(2026, 11, 22, 23), 2),
    ...at(e, DateTime(2026, 11, 23, 1), 1),
    ...at(e, DateTime(2025, 5, 1, 1), 1), // last year
  ];
  // November is counted (build 34+): 100 real minutes.
  final nov = ListeningStats(DateTime(2026, 11), 100 * 60000, {});

  test('the year from history and listening time', () {
    final r = buildRewind(
      year: 2026,
      plays: plays,
      statsMonths: {'2026-11': nov},
      languageOf: (t) => t.artists.first.name == 'Arijit'
          ? SongLanguage.hindi
          : SongLanguage.punjabi,
      usedJam: true,
    );
    // March estimated (9 plays x 200 s = 30 min) + November counted (100).
    expect(r.minutes, 130);
    expect(r.minutesExact, isFalse);
    expect(r.topSongs.map((s) => s.track.id), ['a', 'c', 'b', 'd', 'e']);
    expect(r.topSongs.first.plays, 10);
    expect(r.topArtists.first.name, 'Arijit');
    expect(r.songCount, 5);
    expect(r.artistCount, 4);
    expect(r.monthTop.map((m) => (m.month, m.artist.name)),
        [(3, 'Arijit'), (11, 'Diljit')]);
    expect(r.onRepeat?.plays, 6);
    expect(r.onRepeat?.song.track.id, 'a');
    expect(r.biggestDay?.day, DateTime(2026, 3, 10));
    expect(r.longestStreak, 4); // 20-23 Nov
    expect(r.timeOfDay, 'night');
    expect(r.newArtists, 3, reason: 'only AP Dhillon was heard before 2026');
    expect(r.firstSong?.song.track.id, 'a');
    expect(r.languages.first.language, SongLanguage.hindi);
    expect(r.languages.fold(0, (s, l) => s + l.percent), 100);
    expect(r.listeningAge, isNull, reason: 'no release years');
    expect(r.usedJam, isTrue);
  });

  test('a Rewind needs 5 hours and 20 different songs', () {
    bool enough(int songs, int minutes) => buildRewind(
          year: 2026,
          plays: [for (var i = 0; i < songs; i++) ...at(_t('s$i', 'X'), DateTime(2026, 12, 1), 1)],
          statsMonths: {'2026-12': ListeningStats(DateTime(2026, 12), minutes * 60000, {})},
        ).enough;
    expect(enough(20, 300), isTrue);
    expect(enough(19, 300), isFalse, reason: 'too few songs');
    expect(enough(40, 299), isFalse, reason: 'too little time');
    expect(buildRewind(year: 2026, plays: plays, statsMonths: {'2026-11': nov}).enough, isFalse,
        reason: '5 songs and 130 minutes: just started');
  });

  test('listening age: weighted median year + 17, only with enough data', () {
    final many = [
      for (var i = 0; i < 24; i++) ...at(_t('s$i', 'X$i'), DateTime(2026, 6, 1 + i), 2)
    ];
    final years = {for (var i = 0; i < 24; i++) 's$i': i < 14 ? 1995 : 2020};
    final r = buildRewind(year: 2026, plays: many, statsMonths: {}, years: years);
    expect(r.medianYear, 1995);
    expect(r.listeningAge, 2026 - 1995 + 17);
    final few = buildRewind(
        year: 2026, plays: many, statsMonths: {}, years: {'s0': 1980});
    expect(few.listeningAge, isNull);
  });

  test('listening age ignores the long tail nobody looked up', () {
    final plays = [
      for (var i = 0; i < 30; i++) ...at(_t('top$i', 'T$i'), DateTime(2026, 3, 1 + i % 28), 5),
      for (var i = 0; i < 300; i++) ...at(_t('tail$i', 'L$i'), DateTime(2026, 5, 1 + i % 28), 1),
    ];
    final years = {for (var i = 0; i < 30; i++) 'top$i': 2008};
    final r = buildRewind(year: 2026, plays: plays, statsMonths: {}, years: years);
    expect(r.listeningAge, 2026 - 2008 + 17, reason: 'before 62 the tail hid it');
    expect(r.ageSongs, 30);
  });

  test('Jam counts come from the synced listening stats', () {
    final a = ListeningStats(DateTime(2026), 0, {})
      ..jamSessions['2026'] = 2
      ..jamSongs['2026'] = 17;
    final b = ListeningStats.fromJson(a.toJson())..add(a);
    expect(b.jamSessions['2026'], 4);
    expect(b.jamSongs['2026'], 34);
    final r = buildRewind(
        year: 2026,
        plays: [for (var i = 0; i < 6; i++) ...at(_t('j$i', 'J'), DateTime(2026, 7, 1 + i), 3)],
        statsMonths: {},
        jamSessions: 4,
        jamSongs: 34);
    expect(r.usedJam, isTrue);
    expect(r.jamSessions, 4);
  });

  test('no history before the year: no "new artists" slide', () {
    final r = buildRewind(
        year: 2026,
        plays: plays.where((p) => p.at.year == 2026).toList(),
        statsMonths: {});
    expect(r.newArtists, isNull);
    expect(r.minutesExact, isFalse);
  });

  test('the Rewind window', () {
    expect(rewindYearFor(DateTime(2026, 12, 1)), 2026);
    expect(rewindYearFor(DateTime(2027, 1, 7)), 2026);
    // 31 Jan by default (owner, 14 Dec 2026); the admin can pick 7 Jan or 28 Feb.
    expect(rewindYearFor(DateTime(2027, 1, 8)), 2026);
    expect(rewindYearFor(DateTime(2027, 1, 31)), 2026);
    expect(rewindYearFor(DateTime(2027, 2, 1)), isNull);
    expect(rewindYearFor(DateTime(2027, 1, 8), until: 'jan7'), isNull);
    expect(rewindYearFor(DateTime(2027, 2, 28), until: 'feb28'), 2026);
    expect(rewindYearFor(DateTime(2027, 3, 1), until: 'feb28'), isNull);
    expect(rewindYearFor(DateTime(2027, 1, 20), until: 'nonsense'), 2026);
    expect(rewindYearFor(DateTime(2026, 11, 30)), isNull);
  });
}
