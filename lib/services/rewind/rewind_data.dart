// JARX Rewind (2.3.4+62): the year in music, worked out on the phone from
// what it already keeps. Nothing is uploaded.
// - Play history (every song kept past 20 s, all phones of the account,
//   kept forever unless the user set a cleanup): counts, time of day, days,
//   streaks, firsts.
// - Listening time (since build 34, 13 Nov 2026): real minutes. Months
//   before it are estimated from the history (song lengths).
// - Release years (album year, else one iTunes lookup per song, cached) for
//   the listening age.

import 'dart:convert';
import 'dart:developer';

import 'package:Bloomee/core/models/exported.dart';
import 'package:Bloomee/core/models/track_signal.dart' show artistKeyOf;
import 'package:Bloomee/services/ai/saathi.dart' show MoodTags;
import 'package:Bloomee/services/db/dao/settings_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';
import 'package:Bloomee/services/db/global_db.dart';
import 'package:Bloomee/services/db/mappers/media_item_mapper.dart';
import 'package:Bloomee/services/media_kind.dart';
import 'package:Bloomee/services/player/listening_time.dart';
import 'package:Bloomee/services/recommendations/song_card.dart';
import 'package:http/http.dart' as http;
import 'package:isar_community/isar.dart';

typedef Play = ({DateTime at, Track track});

class RewindSong {
  RewindSong(this.track, this.plays, this.ms);
  final Track track;
  final int plays, ms;
  String get title => track.title;
  String get artist => track.artists.isEmpty ? '' : track.artists.first.name;
  String? get art => artOf(track);
}

class RewindArtist {
  RewindArtist(this.name, this.ms, this.plays, this.art);
  final String name;
  final int ms, plays;
  final String? art;
  int get minutes => ms ~/ 60000;
}

/// The cover to show for [t] (largest known).
String? artOf(Track t) {
  final a = t.thumbnail;
  final url = a.urlHigh ?? a.url;
  return url.isEmpty ? null : url;
}

class RewindData {
  RewindData({
    required this.year,
    required this.minutes,
    required this.minutesExact,
    required this.songCount,
    required this.artistCount,
    required this.topSongs,
    required this.topArtists,
    required this.monthTop,
    required this.languages,
    required this.moods,
    required this.hours,
    required this.biggestDay,
    required this.onRepeat,
    required this.longestStreak,
    required this.newArtists,
    required this.firstSong,
    required this.listeningAge,
    required this.medianYear,
    required this.usedJam,
    this.ageSongs = 0,
    this.jamSessions = 0,
    this.jamSongs = 0,
  });
  final int year, minutes, songCount, artistCount, longestStreak;

  /// Whether [minutes] is all counted time (false: partly estimated).
  final bool minutesExact;

  /// Up to 50, most played first.
  final List<RewindSong> topSongs;
  final List<RewindArtist> topArtists;

  /// Each month's #1 artist, in order (months with no plays left out).
  final List<({int month, RewindArtist artist})> monthTop;

  /// Share of plays in percent, biggest first ("other" left out).
  final List<({SongLanguage language, int percent})> languages;
  final List<({Mood mood, int percent})> moods;

  /// Plays per hour of the day (0-23).
  final List<int> hours;
  final ({DateTime day, int plays, int minutes})? biggestDay;
  final ({RewindSong song, DateTime day, int plays})? onRepeat;

  /// Artists first heard this year; null when the history starts this
  /// year (everyone would be "new").
  final int? newArtists;
  final ({RewindSong song, DateTime at})? firstSong;
  final int? listeningAge, medianYear;

  /// How many songs with a known year the listening age comes from.
  final int ageSongs;
  final bool usedJam;

  /// Jams joined or started this year, and songs heard in them (counted
  /// from 62; [usedJam] can be true with 0 here).
  final int jamSessions, jamSongs;

  /// Enough listening for a Rewind at all; below it the tile stays hidden
  /// (someone who just started has no story yet).
  bool get enough => songCount >= rewindMinSongs && minutes >= rewindMinMinutes;

  /// "night owl" etc.: the part of the day with the most plays.
  String get timeOfDay {
    int sum(int a, int b) =>
        [for (var h = a; h < b; h++) hours[h % 24]].fold(0, (x, y) => x + y);
    final parts = {
      'morning': sum(5, 12),
      'afternoon': sum(12, 17),
      'evening': sum(17, 21),
      'night': sum(21, 29),
    };
    return parts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }
}

const _defaultSongMs = 210000;

/// Works out the Rewind of [year] from plain inputs (tested without a DB).
/// [plays]: the play history (any order, any years). [statsMonths]: the
/// listening-time months ("2026-11" → counts). [years]: song id → release
/// year. [moodOf]: song → its moods. [languageOf]: song → language.
RewindData buildRewind({
  required int year,
  required List<Play> plays,
  required Map<String, ListeningStats> statsMonths,
  Map<String, int> years = const {},
  Set<Mood> Function(Track)? moodOf,
  SongLanguage Function(Track)? languageOf,
  bool usedJam = false,
  int jamSessions = 0,
  int jamSongs = 0,
}) {
  final mine = plays.where((p) => p.at.year == year).toList()
    ..sort((a, b) => a.at.compareTo(b.at));
  final earlier = plays.where((p) => p.at.year < year);

  // Minutes: counted where there are counts, else estimated.
  var ms = 0;
  var exact = true;
  for (var m = 1; m <= 12; m++) {
    final counted = statsMonths['$year-${m.toString().padLeft(2, '0')}'];
    final monthPlays = mine.where((p) => p.at.month == m);
    if (counted != null && counted.totalMs > 0) {
      ms += counted.totalMs;
    } else if (monthPlays.isNotEmpty) {
      exact = false;
      for (final p in monthPlays) {
        ms += p.track.durationMs?.toInt() ?? _defaultSongMs;
      }
    }
  }
  int countedMs(String id) {
    var t = 0;
    for (final e in statsMonths.entries) {
      if (e.key.startsWith('$year-')) t += e.value.songs[id]?.ms ?? 0;
    }
    return t;
  }

  // Songs and artists, by plays (then time).
  final byId = <String, List<Play>>{};
  for (final p in mine) {
    (byId[p.track.id] ??= []).add(p);
  }
  int songMs(String id, List<Play> ps) {
    final c = countedMs(id);
    final est = ps.length * (ps.first.track.durationMs?.toInt() ?? _defaultSongMs);
    return c > est ? c : est;
  }

  final songs = [
    for (final e in byId.entries)
      RewindSong(e.value.last.track, e.value.length, songMs(e.key, e.value))
  ]..sort((a, b) =>
      b.plays != a.plays ? b.plays.compareTo(a.plays) : b.ms.compareTo(a.ms));

  List<RewindArtist> artistsOf(Iterable<RewindSong> list) {
    final acc = <String, ({String name, int ms, int plays, String? art})>{};
    for (final s in list) {
      final key = artistKeyOf(s.artist);
      if (key.isEmpty) continue;
      final a = acc[key];
      acc[key] = (
        name: a?.name ?? s.artist,
        ms: (a?.ms ?? 0) + s.ms,
        plays: (a?.plays ?? 0) + s.plays,
        art: a?.art ?? s.art, // their most played song's cover
      );
    }
    return [
      for (final a in acc.values) RewindArtist(a.name, a.ms, a.plays, a.art)
    ]..sort((a, b) => b.ms.compareTo(a.ms));
  }

  final artists = artistsOf(songs);

  final monthTop = <({int month, RewindArtist artist})>[];
  for (var m = 1; m <= 12; m++) {
    final monthSongs = <String, List<Play>>{};
    for (final p in mine.where((p) => p.at.month == m)) {
      (monthSongs[p.track.id] ??= []).add(p);
    }
    if (monthSongs.isEmpty) continue;
    final top = artistsOf([
      for (final ps in monthSongs.values)
        RewindSong(ps.last.track, ps.length,
            ps.length * (ps.first.track.durationMs?.toInt() ?? _defaultSongMs))
    ]);
    if (top.isNotEmpty) monthTop.add((month: m, artist: top.first));
  }

  // Languages and moods, weighted by plays.
  List<({T key, int percent})> shares<T>(Map<T, int> m) {
    final total = m.values.fold(0, (a, b) => a + b);
    if (total == 0) return [];
    final list = [
      for (final e in m.entries)
        (key: e.key, percent: (e.value * 100 / total).round())
    ]..sort((a, b) => b.percent.compareTo(a.percent));
    return list.where((e) => e.percent > 0).toList();
  }

  final langCount = <SongLanguage, int>{};
  final moodCount = <Mood, int>{};
  for (final s in songs) {
    final l = languageOf?.call(s.track);
    if (l != null && l != SongLanguage.other) {
      langCount[l] = (langCount[l] ?? 0) + s.plays;
    }
    for (final mood in moodOf?.call(s.track) ?? const <Mood>{}) {
      moodCount[mood] = (moodCount[mood] ?? 0) + s.plays;
    }
  }

  // Time of day, days, streaks.
  final hours = List<int>.filled(24, 0);
  final days = <DateTime, List<Play>>{};
  for (final p in mine) {
    hours[p.at.hour]++;
    (days[DateTime(p.at.year, p.at.month, p.at.day)] ??= []).add(p);
  }
  ({DateTime day, int plays, int minutes})? biggest;
  ({RewindSong song, DateTime day, int plays})? repeat;
  for (final e in days.entries) {
    final dayMs = e.value.fold<int>(
        0, (a, p) => a + (p.track.durationMs?.toInt() ?? _defaultSongMs));
    if (biggest == null || e.value.length > biggest.plays) {
      biggest = (day: e.key, plays: e.value.length, minutes: dayMs ~/ 60000);
    }
    final perSong = <String, List<Play>>{};
    for (final p in e.value) {
      (perSong[p.track.id] ??= []).add(p);
    }
    for (final ps in perSong.values) {
      if (ps.length >= 3 && (repeat == null || ps.length > repeat.plays)) {
        repeat = (
          song: songs.firstWhere((s) => s.track.id == ps.first.track.id),
          day: e.key,
          plays: ps.length
        );
      }
    }
  }
  final sortedDays = days.keys.toList()..sort();
  var streak = 0, run = 0;
  DateTime? prev;
  for (final d in sortedDays) {
    run = prev != null && d.difference(prev).inHours <= 25 ? run + 1 : 1;
    if (run > streak) streak = run;
    prev = d;
  }

  // New artists: only when the history reaches back before this year.
  int? fresh;
  if (earlier.isNotEmpty) {
    final before = {
      for (final p in earlier)
        for (final a in p.track.artists.take(1)) artistKeyOf(a.name)
    };
    fresh = artists.where((a) => !before.contains(artistKeyOf(a.name))).length;
  }

  // Listening age: minutes-weighted median release year + 17. Years are
  // looked up for the top 120 songs only, so it's measured against those:
  // at least 12 dated songs covering half of their time.
  int? age, median;
  final looked = songs.take(120).toList();
  final dated = [
    for (final s in looked)
      if (years[s.track.id] case final y? when y > 1900 && y <= year)
        (year: y, ms: s.ms)
  ]..sort((a, b) => a.year.compareTo(b.year));
  final datedMs = dated.fold(0, (a, d) => a + d.ms);
  final lookedMs = looked.fold(0, (a, s) => a + s.ms);
  if (dated.length >= 12 && lookedMs > 0 && datedMs * 2 >= lookedMs) {
    var acc = 0;
    for (final d in dated) {
      acc += d.ms;
      if (acc * 2 >= datedMs) {
        median = d.year;
        break;
      }
    }
    age = (year - median! + 17).clamp(13, 80);
  }

  return RewindData(
    year: year,
    minutes: ms ~/ 60000,
    minutesExact: exact,
    songCount: songs.length,
    artistCount: artists.length,
    topSongs: songs.take(50).toList(),
    topArtists: artists.take(5).toList(),
    monthTop: monthTop,
    languages: [
      for (final s in shares(langCount)) (language: s.key, percent: s.percent)
    ],
    moods: [for (final s in shares(moodCount)) (mood: s.key, percent: s.percent)],
    hours: hours,
    biggestDay: biggest,
    onRepeat: repeat,
    longestStreak: streak,
    newArtists: fresh,
    firstSong: mine.isEmpty
        ? null
        : (
            song: songs.firstWhere((s) => s.track.id == mine.first.track.id),
            at: mine.first.at
          ),
    listeningAge: age,
    medianYear: median,
    ageSongs: age == null ? 0 : dated.length,
    usedJam: usedJam || jamSessions > 0,
    jamSessions: jamSessions,
    jamSongs: jamSongs,
  );
}

/// The years JARX Jam was used in (written by the first 62 developer build
/// only; Jams are now counted in [ListeningStats.jamSessions]).
const jamYearsKey = 'jamUsedYears';

const _yearsKey = 'rewindYears1';

/// The least listening in a year before its Rewind shows: 5 hours and 20
/// different songs.
const rewindMinMinutes = 300, rewindMinSongs = 20;

final _enough = <int, Future<bool>>{};

/// Whether [year] has [RewindData.enough] listening (worked out once per
/// app run, without any lookups).
Future<bool> rewindEnough(int year) => _enough[year] ??= () async {
      try {
        final stats = await ListeningTime.loadAllPhones();
        return buildRewind(
                year: year,
                plays: await _loadPlays(year),
                statsMonths: stats.months)
            .enough;
      } catch (e) {
        log('Rewind check: $e', name: 'Rewind');
        return false;
      }
    }();

/// Reads everything and works out [year]'s Rewind.
Future<RewindData> loadRewind(int year) async {
  final plays = await _loadPlays(year);
  final stats = await ListeningTime.loadAllPhones();
  final dao = SettingsDAO(DBProvider.db);
  final usedJam = ((await dao.getSettingStr(jamYearsKey)) ?? '')
      .split(',')
      .contains('$year');

  // A first pass for the top songs, then their years, moods and languages.
  final first =
      buildRewind(year: year, plays: plays, statsMonths: stats.months);
  final top = first.topSongs.map((s) => s.track).toList();
  final years =
      await _releaseYears(buildRewindSongs(plays, year).take(120).toList());
  final jamSessions = stats.jamSessions['$year'] ?? 0;
  final jamSongs = stats.jamSongs['$year'] ?? 0;
  try {
    await MoodTags.fetch(top);
  } catch (_) {}
  final reader = SongCardReader(
    songKey: MoodTags.keyOf,
    aiMoods: MoodTags.of,
    artistLanguages: learnArtistLanguages(plays.map((p) => p.track)),
  );
  return buildRewind(
    year: year,
    plays: plays,
    statsMonths: stats.months,
    years: years,
    moodOf: (t) => reader.read(t).moods,
    languageOf: (t) => reader.read(t).language ?? SongLanguage.other,
    usedJam: usedJam,
    jamSessions: jamSessions,
    jamSongs: jamSongs,
  );
}

/// Every play before the end of [year], videos left out.
Future<List<Play>> _loadPlays(int year) async {
  final isar = await DBProvider.db;
  final rows = await isar.playbackHistoryDBs
      .filter()
      .playedAtLessThan(DateTime(year + 1))
      .findAll();
  await Future.wait(rows.map((r) => r.track.load()));
  await MediaKinds.load();
  return [
    for (final r in rows)
      if (r.track.value case final t?)
        if (trackDBToTrack(t) case final track
            when MediaKinds.of(track) != MediaKind.video)
          (at: r.playedAt, track: track)
  ];
}

bool _prefetching = false;

/// While the Rewind tile shows: looks up the release years of [year]'s top
/// 120 songs in the background, one every 3 s (iTunes allows ~20 a minute),
/// so the listening age is ready when Rewind opens. Cached; runs once.
Future<void> prefetchRewindYears(int year) async {
  if (_prefetching) return;
  _prefetching = true;
  try {
    if (!await rewindEnough(year)) return;
    final plays = await _loadPlays(year);
    await _releaseYears(buildRewindSongs(plays, year).take(120).toList(),
        max: 120, gap: const Duration(seconds: 3));
  } catch (e) {
    log('Rewind years: $e', name: 'Rewind');
  }
}

/// [year]'s songs, most played first (one per id).
List<Track> buildRewindSongs(List<Play> plays, int year) {
  final count = <String, int>{};
  final track = <String, Track>{};
  for (final p in plays.where((p) => p.at.year == year)) {
    count[p.track.id] = (count[p.track.id] ?? 0) + 1;
    track[p.track.id] = p.track;
  }
  final ids = count.keys.toList()
    ..sort((a, b) => count[b]!.compareTo(count[a]!));
  return [for (final id in ids) track[id]!];
}

/// Release year per song id: the album's year, else iTunes Search (free,
/// no key; the iTunes suggestions plugin already uses it), cached.
Future<Map<String, int>> _releaseYears(List<Track> tracks,
    {int max = 15, Duration gap = Duration.zero}) async {
  final dao = SettingsDAO(DBProvider.db);
  final cache = <String, int>{};
  try {
    final raw = await dao.getSettingStr(_yearsKey);
    if (raw != null) {
      (jsonDecode(raw) as Map)
          .forEach((k, v) => cache['$k'] = (v as num).toInt());
    }
  } catch (_) {}
  final out = <String, int>{};
  final ask = <Track>[];
  for (final t in tracks) {
    final y = int.tryParse(
        RegExp(r'(19|20)\d\d').firstMatch('${t.album?.year ?? ''}')?[0] ?? '');
    if (y != null) {
      out[t.id] = y;
    } else if (cache[t.id] != null) {
      if (cache[t.id]! > 0) out[t.id] = cache[t.id]!;
    } else {
      ask.add(t);
    }
  }
  // Opening Rewind: 5 at a time, at most [max]; in the background: one
  // every [gap]. iTunes allows ~20 a minute per address; what fails is
  // asked again next time (cached when found).
  Future<void> one(Track t) async {
    final y = await _itunesYear(t);
    if (y == null) return; // network trouble or busy: ask again next time
    cache[t.id] = y;
    if (y > 0) out[t.id] = y;
  }

  if (gap > Duration.zero) {
    for (final (i, t) in ask.take(max).indexed) {
      await one(t);
      if (i % 10 == 9) await dao.putSettingStr(_yearsKey, jsonEncode(cache));
      await Future.delayed(gap);
    }
  } else {
    for (var i = 0; i < ask.length && i < max; i += 5) {
      await Future.wait(ask.skip(i).take(5).map(one));
    }
  }
  await dao.putSettingStr(_yearsKey, jsonEncode(cache));
  return out;
}

/// The song's release year from iTunes, 0 when not found, null on error.
Future<int?> _itunesYear(Track t) async {
  final artist = t.artists.isEmpty ? '' : t.artists.first.name;
  final q = Uri.encodeQueryComponent(
      '${t.title.replaceAll(RegExp(r'\s*[\(\[].*?[\)\]]'), '')} $artist'
          .trim());
  try {
    final res = await http
        .get(Uri.parse(
            'https://itunes.apple.com/search?term=$q&entity=song&limit=3&country=IN'))
        .timeout(const Duration(seconds: 8));
    if (res.statusCode == 403 || res.statusCode == 429) return null;
    if (res.statusCode != 200) return 0;
    final results = (jsonDecode(res.body) as Map)['results'] as List? ?? [];
    final want = artist.toLowerCase();
    for (final r in results) {
      final a = '${r['artistName'] ?? ''}'.toLowerCase();
      if (want.isNotEmpty && !(a.contains(want) || want.contains(a))) continue;
      final y = int.tryParse('${r['releaseDate'] ?? ''}'.split('-').first);
      if (y != null) return y;
    }
    return 0;
  } catch (e) {
    log('iTunes year for "${t.title}": $e', name: 'Rewind');
    return null;
  }
}
