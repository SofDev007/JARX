// The owner's personal messages (admin › Messages). On app start and every
// return to the app, GET /inbox brings new ones; each goes into the bell as
// "Message from Boss" (type 'boss', payload = the server's message id).
// While one hasn't been seen, the bell glows yellow and shakes; opening the
// bell marks them seen here and on the server (POST /inbox/seen), so the
// owner's page shows "Seen".

import 'dart:async';
import 'dart:convert';

import 'package:Bloomee/services/account/account.dart';
import 'package:Bloomee/services/db/dao/notification_dao.dart';
import 'package:Bloomee/services/db/dao/settings_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';
import 'package:flutter/widgets.dart';

const bossType = 'boss';
const bossTitle = 'Message from Boss';

/// The ids not seen yet: those above the highest id already seen.
List<int> unseenIds(Iterable<String?> payloads, int seenUpTo) => [
      for (final p in payloads)
        if ((int.tryParse(p ?? '') ?? 0) > seenUpTo) int.parse(p!)
    ];

class BossInbox {
  BossInbox._();

  /// True while a message from the owner hasn't been opened: the bell glows.
  static final unseen = ValueNotifier<bool>(false);

  static AppLifecycleListener? _life;
  static bool _busy = false;
  static const _seenKey = 'bossSeenUpTo';

  static NotificationDAO get _dao => NotificationDAO(DBProvider.db);
  static SettingsDAO get _settings => SettingsDAO(DBProvider.db);

  /// Checks now and every time the app comes back to the front.
  static void start() {
    _life ??= AppLifecycleListener(onResume: () => unawaited(check()));
    unawaited(check());
  }

  static Future<int> _seenUpTo() async =>
      int.tryParse(await _settings.getSettingStr(_seenKey) ?? '') ?? 0;

  static Future<void> check() async {
    if (_busy) return;
    _busy = true;
    try {
      final res = await Account.instance.api('GET', '/inbox');
      if (res != null && res.statusCode == 200) {
        final list = (jsonDecode(res.body)['messages'] as List?) ?? const [];
        for (final m in list.cast<Map>()) {
          final id = m['id'], text = m['text'];
          if (id is! int || text is! String || text.isEmpty) continue;
          await _dao.putNotification(
              title: bossTitle, body: text, type: bossType, payload: '$id');
        }
      }
    } catch (_) {
      // offline: try again next time
    } finally {
      _busy = false;
    }
    await refresh();
  }

  /// Whether any message in the bell is still unseen.
  static Future<void> refresh() async {
    try {
      final all = await _dao.getNotifications();
      unseen.value = unseenIds(
              all.where((n) => n.type == bossType).map((n) => n.payload),
              await _seenUpTo())
          .isNotEmpty;
    } catch (_) {}
  }

  /// The bell was opened: everything in it is seen.
  static Future<void> markSeen() async {
    try {
      final all = await _dao.getNotifications();
      final ids = unseenIds(
          all.where((n) => n.type == bossType).map((n) => n.payload),
          await _seenUpTo());
      unseen.value = false;
      if (ids.isEmpty) return;
      final top = ids.reduce((a, b) => a > b ? a : b);
      await _settings.putSettingStr(_seenKey, '$top');
      await Account.instance.api('POST', '/inbox/seen', body: {'ids': ids});
    } catch (_) {}
  }
}
