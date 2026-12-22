// Family link, the linked person's side (server: family.js). When the owner
// has linked this account on /admin, JARX asks once per start: Allow or Not
// now. Nothing links without Allow. Settings › Account shows the link with
// Unlink. After either, the remote-control socket reconnects so the server
// moves this phone into (or out of) the owner's room.

import 'dart:convert';

import 'package:Bloomee/core/edition.dart';
import 'package:Bloomee/services/account/account.dart';
import 'package:Bloomee/services/remote_control.dart';
import 'package:flutter/material.dart';

class FamilyLink {
  FamilyLink._();

  /// (status, who) — status 'pending' or 'active'; null: no link.
  static final link = ValueNotifier<(String, String)?>(null);
  static bool _asked = false;

  static Future<void> refresh() async {
    try {
      final res = await Account.instance.api('GET', '/family');
      if (res == null || res.statusCode != 200) return;
      final j = jsonDecode(res.body) as Map;
      final status = j['status'];
      final who = '${j['from'] ?? ''}'.trim().split(RegExp(r'\s+')).first;
      link.value = status is String ? (status, who.isEmpty ? 'The owner' : who) : null;
    } catch (_) {}
  }

  /// Home calls this on start: asks Allow / Not now for a waiting link.
  static Future<void> check(BuildContext context) async {
    await refresh();
    final l = link.value;
    if (_asked || l == null || l.$1 != 'pending' || !context.mounted) return;
    _asked = true;
    final who = l.$2;
    final allow = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('$who wants to link to your phone'),
        content: Text('$who can then play songs on your phones for you, and '
            'sees which song is playing on them. $who never sees your '
            'playlists, Liked songs or history, and you can unlink any time '
            'in Settings › Account.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Not now')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Allow')),
        ],
      ),
    );
    if (allow == true) await _post('/family/allow');
  }

  static Future<void> unlink() => _post('/family/unlink');

  static Future<void> _post(String path) async {
    await Account.instance.api('POST', path);
    await refresh();
    RemoteControl.instance.reconnect();
  }

  /// "Arnav played this for you" wording for the Account tile.
  static String linkedText(String who) => kMomEdition
      ? '$who can play songs on this phone for you, mummy. Tap to unlink.'
      : '$who can play songs on this phone for you. Tap to unlink.';
}
