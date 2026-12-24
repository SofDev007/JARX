// MOM edition: what Mummy plays, for "Mummy's songs" on Home. A play counts
// after 30 s of listening (RecentlyPlayedTracker); plays from the last 45
// days weigh more. Songs the owner plays on her phone through the family link
// (RemoteControl marks them in [familyIds]) don't count. "Don't show this
// here" hides a song from Home only; it stays in All my songs.

import 'dart:convert';

import 'package:Bloomee/services/db/dao/settings_dao.dart';
import 'package:Bloomee/services/db/dao/track_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';
import 'package:Bloomee/src/rust/api/plugin/models.dart';
import 'package:flutter/foundation.dart';

/// [times]: when each play happened, seconds since epoch. A play in the last
/// 45 days counts 1, an older one 0.35.
double playScore(List<int> times, int nowSec) {
  const recent = 45 * 86400;
  var s = 0.0;
  for (final t in times) {
    s += nowSec - t <= recent ? 1 : 0.35;
  }
  return s;
}

/// Song ids, best first (score, then the latest play).
List<String> rankPlays(Map<String, List<int>> plays, int nowSec) =>
    plays.keys.toList()
      ..sort((a, b) {
        final c = playScore(plays[b]!, nowSec)
            .compareTo(playScore(plays[a]!, nowSec));
        return c != 0 ? c : plays[b]!.last.compareTo(plays[a]!.last);
      });

class MomPlays {
  MomPlays._();

  static const _playsKey = 'momPlays1', _hiddenKey = 'momHidden1';

  /// Bumps on every change: Home rebuilds.
  static final changed = ValueNotifier<int>(0);

  /// Songs the owner sent through the family link (not counted).
  // ponytail: a sent song she skips before 30 s stays marked until it next
  // plays, so that one later play of hers isn't counted either.
  static final familyIds = <String>{};

  static Map<String, List<int>>? _plays;
  static Set<String>? _hidden;
  static SettingsDAO get _db => SettingsDAO(DBProvider.db);

  static Future<Map<String, List<int>>> _load() async {
    if (_plays != null) return _plays!;
    try {
      final raw = await _db.getSettingStr(_playsKey);
      final m = raw == null ? const {} : jsonDecode(raw) as Map;
      _plays = {
        for (final e in m.entries)
          '${e.key}': [for (final t in e.value as List) (t as num).toInt()]
      };
    } catch (_) {
      _plays = {};
    }
    return _plays!;
  }

  static Future<Set<String>> hidden() async {
    if (_hidden != null) return _hidden!;
    try {
      final raw = await _db.getSettingStr(_hiddenKey);
      _hidden =
          raw == null ? {} : {for (final i in jsonDecode(raw) as List) '$i'};
    } catch (_) {
      _hidden = {};
    }
    return _hidden!;
  }

  /// [track] played for 30 s.
  static Future<void> record(Track track) async {
    if (familyIds.remove(track.id)) return;
    final plays = await _load();
    final list = plays.putIfAbsent(track.id, () => []);
    list.add(DateTime.now().millisecondsSinceEpoch ~/ 1000);
    if (list.length > 200) list.removeRange(0, list.length - 200);
    await _db.putSettingStr(_playsKey, jsonEncode(plays));
    changed.value++;
  }

  static Future<void> hide(String id) async {
    final h = await hidden();
    h.add(id);
    await _db.putSettingStr(_hiddenKey, jsonEncode(h.toList()));
    changed.value++;
  }

  /// Everything she has played, most played first.
  static Future<List<Track>> all() async {
    final plays = await _load();
    if (plays.isEmpty) return const [];
    final ids = rankPlays(plays, DateTime.now().millisecondsSinceEpoch ~/ 1000);
    final tracks =
        await TrackDAO(DBProvider.db).getTracksByMediaIds(ids.toSet());
    return [
      for (final id in ids)
        if (tracks[id] case final t?) t
    ];
  }
}

/// MOM: whether the Search screen shows the JioSaavn chip (developer page
/// checkbox, off by default). Hiding the chip changes nothing else: the
/// JioSaavn fallback for songs YouTube can't play keeps working.
class MomJioSaavnChip {
  static final shown = ValueNotifier<bool>(false);
  static const _key = 'momShowJioSaavn';

  static Future<void> load() async => shown.value =
      (await SettingsDAO(DBProvider.db).getSettingStr(_key)) == '1';

  static Future<void> set(bool on) async {
    shown.value = on;
    await SettingsDAO(DBProvider.db).putSettingStr(_key, on ? '1' : '0');
  }
}
