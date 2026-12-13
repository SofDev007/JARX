// The birthday wish (owner, 14 Dec 2026). The person's birthday is kept on
// their JARX account (server: PUT /me/birthday), so every phone of theirs
// knows it. On the day: the Birthday page leads the Home card, Jarvix wishes
// them, and at 00:00 the phone itself shows a "Happy birthday" notification
// (BirthdayAlarm.kt; no internet needed). 29 Feb is wished on 28 Feb in
// other years. Asked once: in the first-run flow, or once on Home for people
// who were already using JARX.

import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';

import 'package:Bloomee/services/account/account.dart';
import 'package:Bloomee/services/db/dao/settings_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

/// 'YYYY-MM-DD' → the date, null when empty or not a real date.
DateTime? parseBirthday(String? s) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s ?? '');
  if (m == null) return null;
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  final date = DateTime(y, mo, d);
  return date.year == y && date.month == mo && date.day == d ? date : null;
}

String birthdayString(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

bool _leap(int y) => (y % 4 == 0 && y % 100 != 0) || y % 400 == 0;

/// Whether [now] is the birthday [b] (29 Feb → 28 Feb in other years).
bool isBirthdayOn(DateTime b, DateTime now) {
  final day = b.month == 2 && b.day == 29 && !_leap(now.year) ? 28 : b.day;
  return now.month == b.month && now.day == day;
}

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July',
  'August', 'September', 'October', 'November', 'December',
];

/// "14 December" (the day and month only).
String birthdayLabel(DateTime b) => '${b.day} ${_months[b.month - 1]}';

String firstName(String name) {
  final n = name.trim().split(RegExp(r'\s+')).first;
  return n.isEmpty ? 'friend' : n;
}

class Birthday {
  Birthday._();

  /// The signed-in person's birthday, null when not given.
  static final date = ValueNotifier<DateTime?>(null);

  static const _app = MethodChannel('jarx/app');
  static bool _started = false;
  static String _booked = '';

  static bool get isToday {
    final b = date.value;
    return b != null && isBirthdayOn(b, DateTime.now());
  }

  /// Follows the account (sign-in, other phone saved it, sign-out).
  static void start() {
    if (_started) return;
    _started = true;
    Account.instance.state.addListener(_sync);
    _sync();
  }

  static void _sync() {
    final user = Account.instance.user;
    final b = Account.instance.signedIn ? parseBirthday(user?.birthday) : null;
    date.value = b;
    unawaited(_book(b, user?.name ?? ''));
  }

  /// Hands the day to the phone's alarm (once per change).
  static Future<void> _book(DateTime? b, String name) async {
    if (!Platform.isAndroid) return;
    final key = b == null ? '' : '${b.month}-${b.day}-$name';
    if (key == _booked) return;
    _booked = key;
    try {
      await _app.invokeMethod('birthday', {
        'month': b?.month ?? 0,
        'day': b?.day ?? 0,
        'title': 'Happy birthday, ${firstName(name)}! 🎂',
        'text': 'Wishing you a year full of good music. JARX has something for you, tap to open.',
      });
    } catch (e) {
      log('Booking the birthday alarm failed: $e', name: 'Birthday');
    }
  }

  /// Saves [b] on the account. Returns a message to show when it failed.
  static Future<String?> save(DateTime? b) async {
    final res = await Account.instance.api('PUT', '/me/birthday',
        body: {'birthday': b == null ? null : birthdayString(b)});
    if (res == null) return 'No connection. Try again in a bit.';
    if (res.statusCode != 200) return "Couldn't save it (${res.statusCode}).";
    try {
      final user = JarxUser.fromJson((jsonDecode(res.body) as Map)['user'] as Map);
      await Account.instance.updated(user);
    } catch (_) {}
    await markAsked();
    // The wish arrives as a notification: ask for that now (Android 13+).
    if (b != null && Platform.isAndroid) {
      try {
        if (!await Permission.notification.isGranted) {
          await Permission.notification.request();
        }
      } catch (_) {}
    }
    return null;
  }

  static String get _askedKey => 'birthdayAsked:${Account.instance.user?.id ?? ''}';

  /// Asked once per account on this phone ("Not now" counts).
  static Future<bool> shouldAsk() async {
    if (!Account.instance.signedIn || date.value != null) return false;
    return (await SettingsDAO(DBProvider.db).getSettingStr(_askedKey)) == null;
  }

  static Future<void> markAsked() =>
      SettingsDAO(DBProvider.db).putSettingStr(_askedKey, '1');

  /// Developer page: the real notification in [seconds] (needs a saved
  /// birthday; afterwards the real one is booked again). False: none saved.
  static Future<bool> testNotification({int seconds = 60}) async {
    if (!Platform.isAndroid || date.value == null) return false;
    await _app.invokeMethod('birthdayTest', {'seconds': seconds});
    return true;
  }
}
