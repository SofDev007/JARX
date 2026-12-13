// Playback health (2.3.4+62): how many songs played / failed to play per
// source (plugin) and plugin version, per hour, with the kind of error.
// No song names. Finished hours go to the server (POST /health), which
// alerts the owner when a source starts failing for many people
// (server/src/health.js). Network trouble on the phone is not counted.

import 'dart:async';
import 'dart:convert';
import 'dart:developer';

import 'package:Bloomee/core/di/service_locator.dart';
import 'package:Bloomee/plugins/utils/media_id.dart' show pluginIdOf;
import 'package:Bloomee/services/account/account.dart';
import 'package:Bloomee/services/db/dao/settings_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';

/// The kind of failure, from its message (no details sent).
String failureKind(Object error) {
  final m = error.toString().toLowerCase();
  if (m.contains('403')) return 'http403';
  if (m.contains('429')) return 'http429';
  if (m.contains('timeout') || m.contains('timed out')) return 'timeout';
  if (m.contains('sign in') || m.contains('bot') || m.contains('confirm')) {
    return 'bot_check';
  }
  if (m.contains('unavailable') || m.contains('not available')) {
    return 'unavailable';
  }
  if (m.contains('no streams') || m.contains('no stream')) return 'no_stream';
  if (m.contains('not loaded')) return 'plugin_off';
  if (m.contains('broke')) return 'stream_broke';
  return 'other';
}

/// Hour start (ms) → "source@version" → counts.
typedef HealthCounts = Map<int, Map<String, ({int played, int failed, Map<String, int> kinds})>>;

/// Adds one play or failure to [counts].
void addCount(HealthCounts counts, DateTime at, String source, String version,
    {String? failedKind}) {
  final hour = at.millisecondsSinceEpoch ~/ 3600000 * 3600000;
  final key = '$source@$version';
  final m = counts[hour] ??= {};
  final c = m[key] ?? (played: 0, failed: 0, kinds: <String, int>{});
  m[key] = failedKind == null
      ? (played: c.played + 1, failed: c.failed, kinds: c.kinds)
      : (
          played: c.played,
          failed: c.failed + 1,
          kinds: {...c.kinds, failedKind: (c.kinds[failedKind] ?? 0) + 1}
        );
}

/// The finished hours of [counts] (before [now]'s hour) as the server
/// wants them.
List<Map<String, dynamic>> finishedHours(HealthCounts counts, DateTime now) {
  final current = now.millisecondsSinceEpoch ~/ 3600000 * 3600000;
  return [
    for (final e in counts.entries)
      if (e.key < current)
        {
          'hour': e.key,
          'sources': [
            for (final s in e.value.entries)
              {
                'source': s.key.split('@').first,
                'version': s.key.split('@').last,
                'played': s.value.played,
                'failed': s.value.failed,
                if (s.value.kinds.isNotEmpty) 'kinds': s.value.kinds,
              }
          ],
        }
  ];
}

class PlayHealth {
  PlayHealth._();

  static const _key = 'playHealth1';
  static final HealthCounts _counts = {};
  static bool _loaded = false;
  static Timer? _save, _hourly;

  static Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = await SettingsDAO(DBProvider.db).getSettingStr(_key);
      if (raw == null) return;
      for (final h in (jsonDecode(raw) as Map).entries) {
        _counts[int.parse('${h.key}')] = {
          for (final s in (h.value as Map).entries)
            '${s.key}': (
              played: (s.value['p'] as num).toInt(),
              failed: (s.value['f'] as num).toInt(),
              kinds: {
                for (final k in (s.value['k'] as Map? ?? {}).entries)
                  '${k.key}': (k.value as num).toInt()
              },
            )
        };
      }
    } catch (e) {
      log('Reading play health failed: $e', name: 'PlayHealth');
    }
  }

  static Future<void> _persist() async {
    // Two days at most, if the server can't be reached.
    final keep = DateTime.now().millisecondsSinceEpoch - 48 * 3600000;
    _counts.removeWhere((h, _) => h < keep);
    await SettingsDAO(DBProvider.db).putSettingStr(
        _key,
        jsonEncode({
          for (final h in _counts.entries)
            '${h.key}': {
              for (final s in h.value.entries)
                s.key: {'p': s.value.played, 'f': s.value.failed, 'k': s.value.kinds}
            }
        }));
  }

  static final _versions = <String, String>{};

  static Future<String> _version(String pluginId) async {
    if (_versions[pluginId] case final v?) return v;
    try {
      for (final p in await ServiceLocator.pluginService.getAvailablePlugins()) {
        _versions[p.manifest.id] = p.manifest.version;
      }
    } catch (_) {}
    return _versions[pluginId] ?? '?';
  }

  /// Plugins were updated: read their versions again.
  static void pluginsChanged() => _versions.clear();

  static Future<void> _count(String trackId, {String? failedKind}) async {
    final source = pluginIdOf(trackId);
    if (source == null || source == 'local') return;
    await _load();
    addCount(_counts, DateTime.now(), source, await _version(source),
        failedKind: failedKind);
    _save?.cancel();
    _save = Timer(const Duration(seconds: 5), () => unawaited(_persist()));
  }

  /// [trackId] started playing from its own source.
  static void played(String trackId) => unawaited(_count(trackId));

  /// [trackId] could not be played from its own source.
  static void failed(String trackId, Object error) =>
      unawaited(_count(trackId, failedKind: failureKind(error)));

  /// Sends finished hours now and then every hour.
  static void start() {
    _hourly ??= Timer.periodic(const Duration(minutes: 30), (_) => send());
    unawaited(send());
  }

  static Future<void> send() async {
    try {
      await _load();
      if (!Account.instance.signedIn) return;
      final hours = finishedHours(_counts, DateTime.now());
      if (hours.isEmpty) return;
      final res = await Account.instance
          .api('POST', '/health', body: {'hours': hours});
      if (res != null && res.statusCode == 200) {
        for (final h in hours) {
          _counts.remove(h['hour']);
        }
        await _persist();
      }
    } catch (e) {
      log('Sending play health failed: $e', name: 'PlayHealth');
    }
  }
}
