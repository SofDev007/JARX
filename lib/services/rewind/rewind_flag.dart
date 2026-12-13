// The owner's app switches (admin page: off / only me / everyone).
// Whether the Home tile "Rewind <year>" shows. The owner switches Rewind on
// the admin page (off / only me / everyone: GET /flags); the app also
// shows it only from 1 Dec to the admin's end date (switch "Rewind shows
// until": 7 Jan / 31 Jan / 28 Feb; 31 Jan when the server says nothing).
// A developer build
// (--dart-define=JARX_REWIND=true) always shows it, for testing.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:Bloomee/services/account/account.dart';
import 'package:Bloomee/services/db/dao/settings_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

const rewindDevBuild = bool.fromEnvironment('JARX_REWIND');

/// The admin's "Rewind shows until" choices: the last day (month, day).
const rewindEnds = {'jan7': (1, 7), 'jan31': (1, 31), 'feb28': (2, 28)};
const rewindEndDefault = 'jan31';

/// The year a Rewind on [now] is about: December → this year, from January
/// to the end date [until] (see [rewindEnds]) → last year; null otherwise.
int? rewindYearFor(DateTime now, {String until = rewindEndDefault}) {
  if (now.month == 12) return now.year;
  final (m, d) = rewindEnds[until] ?? rewindEnds[rewindEndDefault]!;
  if (now.month < m || (now.month == m && now.day <= d)) return now.year - 1;
  return null;
}

class RewindFlag {
  RewindFlag._();

  /// The year to show the tile for, or null (no tile).
  static final year = ValueNotifier<int?>(null);

  /// Christmas mode (admin switch "Christmas"): the Home card, snow, fairy
  /// lights, Jarvix's hat and Christmas chat.
  static final christmas = ValueNotifier<bool>(false);

  /// Which page of the Home card comes first (admin switch "Home card
  /// order"): 'auto' (Rewind first until 26 Dec, then Christmas/New Year),
  /// 'rewind' or 'christmas'.
  static final homeCardOrder = ValueNotifier<String>('auto');

  /// Reads the owner's switches (GET /flags); the last answer is kept for
  /// offline starts.
  static Future<void> check([DateTime? now]) async {
    now ??= DateTime.now();
    final dao = SettingsDAO(DBProvider.db);
    var flags = <String, dynamic>{};
    try {
      flags = jsonDecode((await dao.getSettingStr('appFlags')) ?? '{}') as Map<String, dynamic>;
    } catch (_) {}
    void apply() {
      final until = '${flags['rewindUntil'] ?? rewindEndDefault}';
      final y = rewindDevBuild
          ? (rewindYearFor(now!, until: until) ?? now.year)
          : rewindYearFor(now!, until: until);
      year.value = (rewindDevBuild || flags['rewind'] == true) ? y : null;
      // 'snow' was the switch's first name (servers before the rename).
      christmas.value = flags['christmas'] == true || flags['snow'] == true;
      final order = flags['homeCardOrder'];
      homeCardOrder.value = order == 'rewind' || order == 'christmas' ? order as String : 'auto';
    }

    apply();
    try {
      final res = await Account.instance.api('GET', '/flags');
      if (res != null && res.statusCode == 200) {
        flags = (jsonDecode(res.body) as Map).cast<String, dynamic>();
        await dao.putSettingStr('appFlags', jsonEncode(flags));
        apply();
      }
    } catch (_) {}
    unawaited(_markForLaunch(christmas.value));
  }

  /// The launch animation plays before the database opens, so it reads
  /// Christmas from a tiny file instead.
  static Future<File> _launchFile() async =>
      File('${(await getApplicationSupportDirectory()).path}/christmas_on');

  static Future<void> _markForLaunch(bool on) async {
    try {
      final f = await _launchFile();
      if (on && !await f.exists()) await f.writeAsString('1');
      if (!on && await f.exists()) await f.delete();
    } catch (_) {}
  }

  /// Whether the launch animation should wear the Santa hat.
  static Future<bool> christmasAtLaunch() async {
    try {
      return await (await _launchFile()).exists();
    } catch (_) {
      return false;
    }
  }
}
