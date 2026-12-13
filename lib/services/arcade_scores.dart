// Best scores of the Arcade games, kept in settings and synced with the
// account as the "arcade" kind (the higher score wins, per game).

import 'dart:math' as math;

import 'package:Bloomee/services/account/account.dart';
import 'package:Bloomee/services/account/sync.dart';
import 'package:Bloomee/services/db/dao/settings_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';

class ArcadeScores {
  ArcadeScores._();

  static const games = {'hop': 'arcade_hop_best', 'slice': 'arcade_slice_best'};

  /// Shared by every Arcade game.
  static const soundKey = 'arcade_hop_sound';

  static SettingsDAO get _settings => SettingsDAO(DBProvider.db);

  static Future<int> best(String game) async =>
      int.tryParse(await _settings.getSettingStr(games[game]!) ?? '') ?? 0;

  /// Saves [score] if it beats the best; true when it did.
  static Future<bool> offer(String game, int score) async {
    if (score <= await best(game)) return false;
    await _settings.putSettingStr(games[game]!, '$score');
    if (Account.instance.signedIn) Sync.instance.schedule();
    return true;
  }

  static Future<Map<String, int>> toJson() async =>
      {for (final g in games.keys) g: await best(g)};

  /// Takes the account's scores where they are higher.
  static Future<void> adopt(Map remote) async {
    for (final g in games.keys) {
      final r = remote[g];
      if (r is num && r > 0) {
        final mine = await best(g);
        final top = math.max(mine, r.toInt());
        if (top != mine) await _settings.putSettingStr(games[g]!, '$top');
      }
    }
  }
}
