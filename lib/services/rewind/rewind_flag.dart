// Whether the Home tile "Rewind <year>" shows. The owner switches Rewind on
// the admin page (off / only me / everyone: GET /flags); the app also
// shows it only from 1 Dec to 7 Jan. A developer build
// (--dart-define=JARX_REWIND=true) always shows it, for testing.

import 'dart:convert';

import 'package:Bloomee/services/account/account.dart';
import 'package:Bloomee/services/db/dao/settings_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';
import 'package:flutter/foundation.dart';

const rewindDevBuild = bool.fromEnvironment('JARX_REWIND');

/// The year a Rewind on [now] is about: December → this year, the first
/// week of January → last year; null outside that window.
int? rewindYearFor(DateTime now) {
  if (now.month == 12) return now.year;
  if (now.month == 1 && now.day <= 7) return now.year - 1;
  return null;
}

class RewindFlag {
  RewindFlag._();

  static const _key = 'rewindOn';

  /// The year to show the tile for, or null (no tile).
  static final year = ValueNotifier<int?>(null);

  static Future<void> check([DateTime? now]) async {
    now ??= DateTime.now();
    if (rewindDevBuild) {
      year.value = rewindYearFor(now) ?? now.year;
      return;
    }
    final y = rewindYearFor(now);
    if (y == null) {
      year.value = null;
      return;
    }
    final dao = SettingsDAO(DBProvider.db);
    var on = (await dao.getSettingStr(_key)) == '1'; // last answer, offline
    year.value = on ? y : null;
    try {
      final res = await Account.instance.api('GET', '/flags');
      if (res != null && res.statusCode == 200) {
        on = (jsonDecode(res.body) as Map)['rewind'] == true;
        await dao.putSettingStr(_key, on ? '1' : '0');
      }
    } catch (_) {}
    year.value = on ? y : null;
  }
}
