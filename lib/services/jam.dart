// Jam: listen together (server/src/jam.js). Every phone in a Jam keeps a
// WebSocket to the Jam's room. What anyone does in the player (play, pause,
// seek, next, previous, start a song or list, add to or change the queue)
// goes to the room instead of being done here (BloomeeMusicPlayer asks
// [send]); the room tells every phone the new state, and each one, this one
// too, follows it: same Jam Queue, same song, same moment (within 2 s).
// Joining, you wait until whoever started the Jam lets you in.

import 'package:Bloomee/screens/widgets/christmas/gift.dart' show giftIdIn, openGift;
import 'package:Bloomee/services/player/listening_time.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show max;

import 'package:Bloomee/core/models/exported.dart';
import 'package:Bloomee/screens/widgets/snackbar.dart';
import 'package:Bloomee/services/account/account.dart';
import 'package:Bloomee/services/bloomee_player.dart';
import 'package:Bloomee/services/plugin_cache_codec.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class JamMember {
  const JamMember(this.id, this.name, {this.host = false});
  final String id, name;
  final bool host;
}

enum JamStatus { none, waiting, inJam }

/// For the animations: let in, turned away, someone at the door.
sealed class JamEvent {
  const JamEvent();
}

class JamAdmitted extends JamEvent {
  const JamAdmitted();
}

class JamDenied extends JamEvent {
  const JamDenied();
}

class JamRequest extends JamEvent {
  const JamRequest(this.member);
  final JamMember member;
}

/// The Jam code in a link or a scanned QR: ".../j/K7Q2PX" or
/// "jarx://jam/K7Q2PX".
String? jamCodeIn(String text) => RegExp(r'(?:/j/|jarx://jam/)([A-Za-z2-9]{6})\b')
    .firstMatch(text)
    ?.group(1)
    ?.toUpperCase();

class JamSession {
  JamSession._();
  static final instance = JamSession._();
  String? _countedJam;
  static const _app = MethodChannel('jarx/app');

  /// The Jam this phone is in, or asked to join (its code), or null.
  final code = ValueNotifier<String?>(null);
  final status = ValueNotifier(JamStatus.none);
  final members = ValueNotifier<List<JamMember>>(const []);

  /// People waiting for this phone (the host) to let them in.
  final requests = ValueNotifier<List<JamMember>>(const []);

  /// The Jam's state as the room sent it: the Jam Queue ('tracks', with
  /// 'by' on added songs), 'idx', 'playing'.
  final room = ValueNotifier<Map<String, dynamic>?>(null);

  /// Who started the Jam (shown while waiting to be let in).
  String hostName = '';
  final _events = StreamController<JamEvent>.broadcast();
  Stream<JamEvent> get events => _events.stream;
  bool get inJam => status.value == JamStatus.inJam;

  String get link => '$jarxServer/j/${code.value ?? ''}';
  String? _myId;
  bool get iStarted =>
      members.value.any((m) => m.id == _myId && m.host) || _startedHere;
  bool _startedHere = false;

  BloomeeMusicPlayer? _player;
  WebSocket? _ws;
  int _clockOffset = 0;
  Map<String, dynamic>? _state;
  Timer? _drift;

  /// While following the room, the player acts here (not sent again).
  bool _following = false;

  void attach(BloomeeMusicPlayer player) => _player = player;

  /// In a Jam and not following the room: the player's action goes to the
  /// room. False when not in a Jam (the player does it itself).
  bool send(String cmd, [Map<String, Object?> args = const {}]) {
    final ws = _ws;
    if (ws == null || _following || !inJam) return false;
    ws.add(jsonEncode({...args, 't': cmd}));
    return true;
  }

  bool sendQueue(List<Track> tracks, int idx, String title) {
    if (_ws == null || _following || !inJam || tracks.isEmpty) return false;
    // ponytail: 150 songs around the one to play (message size).
    final start = max(0, idx - 30);
    return send('load', {
      'title': title,
      'idx': idx - start,
      'tracks': [for (final t in tracks.skip(start).take(150)) _json(t)],
    });
  }

  bool sendTracks(String cmd, List<Track> tracks) =>
      send(cmd, {'tracks': [for (final t in tracks.take(50)) _json(t)]});

  /// The Jam Queue was changed here (a song removed or moved): everyone
  /// gets the new list; the song playing doesn't change.
  void syncQueue(List<Track> tracks, int idx) {
    if (tracks.isEmpty) return;
    final start = max(0, idx - 30);
    send('queue', {
      'idx': idx - start,
      'tracks': [for (final t in tracks.skip(start).take(150)) _json(t)],
    });
  }

  /// The host lets [m] in, or not.
  void answer(JamMember m, {required bool letIn}) {
    _ws?.add(jsonEncode({'t': letIn ? 'approve' : 'deny', 'id': m.id}));
    requests.value = [
      for (final r in requests.value)
        if (r.id != m.id) r
    ];
  }

  static Map<String, dynamic> _json(Track t) => trackToJson(t)..remove('lyrics');

  // ─── Start, join, leave ──────────────────────────────────────────────────

  /// A new Jam with what's playing now. Null when it worked, else why not.
  Future<String?> start() async {
    if (!Account.instance.signedIn) return 'Sign in to start a Jam.';
    final r = await Account.instance.api('POST', '/jam');
    if (r == null || r.statusCode != 200) {
      return "Couldn't start a Jam. Check the internet and try again.";
    }
    final jamCode = (jsonDecode(r.body) as Map)['code'] as String;
    final err = await join(jamCode, starting: true);
    if (err != null) return err;
    // The host is let in at once: wait for the room's hello.
    for (var i = 0; i < 50 && !inJam; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    // The song playing now becomes the Jam's first song, where it is.
    final p = _player;
    if (p != null && p.queueTracks.isNotEmpty) {
      final i = p.currentQueueIndex.clamp(0, p.queueTracks.length - 1);
      final start = max(0, i - 30);
      // As it is: paused stays paused (nothing starts on its own).
      send('load', {
        'title': p.queueTitle.valueOrNull ?? '',
        'idx': i - start,
        'pos': p.engine.position.inMilliseconds,
        'playing': p.engine.playing,
        'tracks': [
          for (final t in p.queueTracks.skip(start).take(150)) _json(t)
        ],
      });
    }
    return null;
  }

  /// Joins the Jam [jamCode]. Null when it worked, else why not.
  Future<String?> join(String jamCode, {bool starting = false}) async {
    if (!Account.instance.signedIn) return 'Sign in to join a Jam.';
    if (code.value == jamCode && _ws != null) return null;
    await leave(quiet: true);
    final ws = await Account.instance.socket('/jam/$jamCode');
    if (ws == null) return "Couldn't join that Jam. It may have ended.";
    _ws = ws..pingInterval = const Duration(seconds: 45);
    _startedHere = starting;
    code.value = jamCode;
    status.value = JamStatus.waiting;
    ws.listen(_onMessage,
        onDone: () => _gone(ws), onError: (_) => _gone(ws), cancelOnError: true);
    _drift = Timer.periodic(const Duration(seconds: 10), (_) => _keepInStep());
    return null;
  }

  /// Leaves the Jam; whoever started it ends it for everyone.
  Future<void> leave({bool quiet = false}) async {
    final ws = _ws;
    if (ws == null) return;
    ws.add(jsonEncode({'t': iStarted ? 'end' : 'leave'}));
    _clear();
    await ws.close();
    if (!quiet) SnackbarService.showMessage('You left the Jam');
  }

  void _gone(WebSocket ws) {
    if (_ws != ws) return;
    _clear();
    SnackbarService.showMessage('The Jam connection dropped');
  }

  void _clear() {
    _ws = null;
    _drift?.cancel();
    _state = null;
    _startedHere = false;
    code.value = null;
    status.value = JamStatus.none;
    members.value = const [];
    requests.value = const [];
    room.value = null;
  }

  // ─── Links and the camera ────────────────────────────────────────────────

  /// Joins from a Jam link JARX was opened with, now or later.
  void listenForLinks() {
    _app.setMethodCallHandler((call) async {
      if (call.method == 'link') _joinFrom(call.arguments as String?);
    });
    _app.invokeMethod<String>('takeLink').then(_joinFrom, onError: (_) {});
  }

  /// Google's code scanner; joins the Jam in the scanned code.
  Future<void> scan() async {
    try {
      final raw = await _app.invokeMethod<String>('scanQr');
      if (raw == null) return;
      if (jamCodeIn(raw) == null) {
        SnackbarService.showMessage("That's not a JARX Jam code");
        return;
      }
      await _joinFrom(raw);
    } catch (_) {
      SnackbarService.showMessage("The scanner didn't open. Try the link instead.");
    }
  }

  Future<void> _joinFrom(String? text) async {
    // A song gift's link comes the same way (Christmas).
    final gift = text == null ? null : giftIdIn(text);
    if (gift != null) {
      await openGift(gift);
      return;
    }
    final c = text == null ? null : jamCodeIn(text);
    if (c == null) return;
    HapticFeedback.mediumImpact();
    final err = await join(c);
    if (err != null) SnackbarService.showMessage(err);
  }

  /// Joins the Jam with the code typed in (6 letters/digits).
  Future<String?> joinCode(String typed) {
    final c = typed.trim().toUpperCase();
    if (!RegExp(r'^[A-Z2-9]{6}$').hasMatch(c)) {
      return Future.value('A Jam code is 6 letters and numbers');
    }
    return join(c);
  }

  // ─── Following the room ──────────────────────────────────────────────────

  void _onMessage(dynamic raw) {
    final Map<String, dynamic> m;
    try {
      m = jsonDecode(raw as String) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final now = m['now'];
    if (now is num) {
      _clockOffset = now.toInt() - DateTime.now().millisecondsSinceEpoch;
    }
    switch (m['t']) {
      case 'waiting':
        _myId = m['id'] as String?;
        hostName = '${m['host'] ?? ''}';
        status.value = JamStatus.waiting;
      case 'hello':
        _myId = m['id'] as String?;
        status.value = JamStatus.inJam;
        // Counted once per Jam (a reconnect says hello again), for Rewind.
        if (_countedJam != code.value) {
          _countedJam = code.value;
          unawaited(ListeningTime.addJamSession());
        }
        if (m['admitted'] == true) _events.add(const JamAdmitted());
        final s = m['state'];
        if (s is Map<String, dynamic>) _follow(s);
      case 'request':
        final r = JamMember('${m['id']}', '${m['name']}');
        if (requests.value.any((x) => x.id == r.id)) return;
        requests.value = [...requests.value, r];
        HapticFeedback.mediumImpact();
        _events.add(JamRequest(r));
      case 'requestGone':
        requests.value = [
          for (final r in requests.value)
            if (r.id != m['id']) r
        ];
      case 'denied':
        _clear();
        _events.add(const JamDenied());
      case 'members':
        members.value = [
          for (final x in (m['members'] as List? ?? const []))
            if (x is Map)
              JamMember('${x['id']}', '${x['name']}', host: x['host'] == true)
        ];
      case 'state':
        final s = m['state'];
        if (s is! Map<String, dynamic>) return;
        _follow(s);
        if (m['byId'] != _myId) _say(m['did'] as String?, '${m['by']}', s);
      case 'ended':
        _clear();
        SnackbarService.showMessage('The Jam has ended');
    }
  }

  void _say(String? did, String by, Map<String, dynamic> s) {
    final title = _title(s);
    final text = switch (did) {
      'load' => '$by played $title',
      'play' => '$by pressed play',
      'pause' => '$by paused',
      'next' => '$by skipped to $title',
      'prev' => '$by went back to $title',
      'add' => '$by added a song to the queue',
      'playNext' => '$by queued a song to play next',
      _ => null,
    };
    if (text != null) SnackbarService.showMessage(text);
  }

  static String _title(Map<String, dynamic> s) {
    final tracks = s['tracks'] as List? ?? const [];
    final i = (s['idx'] as num?)?.toInt() ?? 0;
    return i < tracks.length ? '${(tracks[i] as Map)['title']}' : 'a song';
  }

  /// Where the room's song is now, on this phone's clock.
  static int roomPosition(Map<String, dynamic> s, int localNowMs, int offset) {
    final pos = (s['pos'] as num?)?.toInt() ?? 0;
    if (s['playing'] != true) return pos;
    final at = (s['at'] as num?)?.toInt() ?? 0;
    return pos + (localNowMs + offset - at);
  }

  Future<void> _follow(Map<String, dynamic> s) async {
    _state = s;
    room.value = s;
    final p = _player;
    if (p == null) return;
    final tracks = [
      for (final t in (s['tracks'] as List? ?? const []))
        if (t is Map) trackFromJson(t.cast<String, dynamic>())
    ];
    if (tracks.isEmpty) return;
    final idx = ((s['idx'] as num?)?.toInt() ?? 0).clamp(0, tracks.length - 1);
    final at = roomPosition(
        s, DateTime.now().millisecondsSinceEpoch, _clockOffset);
    final playing = s['playing'] == true;
    _following = true;
    try {
      final mine = p.queueTracks;
      // The song actually playing here. (Not the queue's current one: picking
      // a song moves that at once, before the room answers, and the phone
      // that picked it kept playing the old song.)
      final playingId = p.mediaItem.valueOrNull?.id;
      if (playingId != tracks[idx].id) {
        await p.playTracksAt(tracks, idx,
            title: '${s['title'] ?? 'Jam'}',
            position: at > 1500 ? Duration(milliseconds: at) : null);
        if (!playing) await p.pause();
        return;
      }
      if (!listEquals([for (final t in mine) t.id],
          [for (final t in tracks) t.id])) {
        // Same song, other queue (songs added): just the list changes.
        await p.updateQueueTracks(tracks,
            startIndex: idx, title: '${s['title'] ?? 'Jam'}');
      }
      if (playing != p.engine.playing) playing ? await p.play() : await p.pause();
      if ((p.engine.position.inMilliseconds - at).abs() > 2000) {
        await p.seek(Duration(milliseconds: at));
      }
    } finally {
      _following = false;
    }
  }

  /// Every 10 s: still with the room? (A phone that buffered drifts.)
  void _keepInStep() {
    final s = _state;
    if (s != null && s['playing'] == true) _follow(s);
  }
}
