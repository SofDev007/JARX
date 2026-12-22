// Remote control between the phones signed in to one account. While JARX
// runs and is signed in, this phone keeps a WebSocket to the server
// (GET /remote, relayed by server/src/remote.js), tells it what it plays
// (song, position, volume) whenever that changes, and does what another
// phone asks. It can also control another phone ("control mode"): then the
// player sends everything there (BloomeeMusicPlayer checks [controlling])
// and this phone stays silent.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show min;

import 'package:Bloomee/core/edition.dart';
import 'package:Bloomee/core/models/exported.dart';
import 'package:Bloomee/core/models/media_playlist_model.dart';
import 'package:Bloomee/screens/widgets/snackbar.dart';
import 'package:Bloomee/services/account/account.dart';
import 'package:Bloomee/services/bloomee_player.dart';
import 'package:Bloomee/services/mom_plays.dart';
import 'package:Bloomee/services/plugin_cache_codec.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class RemoteDevice {
  const RemoteDevice(
      {required this.id,
      required this.name,
      this.model = '',
      this.title = '',
      this.artist = '',
      this.art = '',
      this.playing = false,
      this.posMs = 0,
      this.durMs = 0,
      this.vol = 0,
      this.atMs = 0});

  factory RemoteDevice.fromJson(Map<String, dynamic> j, {int clockOffset = 0}) {
    final s = j['state'] is Map ? j['state'] as Map : const {};
    String str(Object? v) => v is String ? v : '';
    int n(Object? v) => v is num ? v.toInt() : 0;
    final model = str(j['model']);
    final name = str(j['name']);
    return RemoteDevice(
        id: str(j['id']),
        name: name.isNotEmpty ? name : (model.isNotEmpty ? model : 'Phone'),
        model: model,
        title: str(s['title']),
        artist: str(s['artist']),
        art: str(s['art']),
        playing: s['playing'] == true,
        posMs: n(s['pos']),
        durMs: n(s['dur']),
        vol: n(s['vol']),
        // The server's time of the report, on this phone's clock.
        atMs: n(s['at']) - clockOffset);
  }

  final String id, name, model, title, artist, art;
  final bool playing;
  final int posMs, durMs, vol, atMs;

  /// How far its song has played by now.
  Duration get position {
    var ms = posMs;
    if (playing && atMs > 0) {
      ms += DateTime.now().millisecondsSinceEpoch - atMs;
    }
    if (durMs > 0 && ms > durMs) ms = durMs;
    return Duration(milliseconds: ms);
  }

  Duration get duration => Duration(milliseconds: durMs);
}

/// This phone's media volume in percent (the same as its volume buttons).
class MediaVolume {
  static const _app = MethodChannel('jarx/app');

  static Future<int?> get() async {
    try {
      return await _app.invokeMethod<int>('getVolume');
    } catch (_) {
      return null;
    }
  }

  static Future<int?> set(int percent) async {
    try {
      return await _app.invokeMethod<int>('setVolume', {'percent': percent});
    } catch (_) {
      return null;
    }
  }
}

class RemoteControl {
  RemoteControl._();
  static final instance = RemoteControl._();

  /// The other phones of this account that have JARX open.
  final devices = ValueNotifier<List<RemoteDevice>>(const []);

  /// The phone this one controls (control mode), or null.
  final target = ValueNotifier<String?>(null);

  /// The phone being controlled, while it's online.
  RemoteDevice? get controlling {
    final id = target.value;
    if (id == null) return null;
    for (final d in devices.value) {
      if (d.id == id) return d;
    }
    return null;
  }

  BloomeeMusicPlayer? _player;
  final _subs = <StreamSubscription<Object?>>[];
  WebSocket? _ws;
  String? _myId;
  int _clockOffset = 0;
  Timer? _retryTimer, _poll;
  int _retries = 0;
  bool _on = false;

  void start(BloomeeMusicPlayer player) {
    if (_on) return;
    _on = true;
    _player = player;
    _subs
      ..add(player.mediaItem.listen((_) => _sendState()))
      ..add(player.playbackState
          .map((s) => s.playing)
          .distinct()
          .listen((_) => _sendState()));
    // Seeks and the volume buttons: checked every 2 s, sent only on a change.
    // ponytail: a poll; a volume-change broadcast receiver if it matters.
    _poll = Timer.periodic(const Duration(seconds: 2), (_) => _sendState());
    _connect();
  }

  void stop() {
    _on = false;
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _retryTimer?.cancel();
    _poll?.cancel();
    _ws?.close();
    _ws = null;
    target.value = null;
    devices.value = const [];
  }

  /// Drop the socket; it reconnects in 5 s (the family link changed, so the
  /// server puts this phone in another room).
  void reconnect() => _ws?.close();

  /// Reconnect now instead of waiting for the next retry (the devices sheet
  /// opened).
  void wake() {
    if (!_on || _ws != null) return;
    _retryTimer?.cancel();
    _connect();
  }

  // ─── Commands to another phone ───────────────────────────────────────────

  void send(RemoteDevice to, String cmd, [Map<String, Object?> args = const {}]) =>
      _ws?.add(jsonEncode({...args, 't': 'cmd', 'to': to.id, 'cmd': cmd}));

  void rename(RemoteDevice d, String name) =>
      _ws?.add(jsonEncode({'t': 'rename', 'id': d.id, 'name': name.trim()}));

  /// Control mode: from now on this phone plays on [d] and stays silent.
  Future<void> control(RemoteDevice d) async {
    target.value = d.id;
    send(d, 'controlled');
    await _player?.pause();
  }

  void stopControlling() => target.value = null;

  /// Ask [d] for its songs: it sends them back ('take') and pauses.
  void moveHere(RemoteDevice d) {
    stopControlling();
    send(d, 'handoff');
  }

  /// Control mode: the player hands over what it would have played.
  void sendCommand(String cmd, [Map<String, Object?> args = const {}]) {
    final d = controlling;
    if (d != null) send(d, cmd, args);
  }

  void sendQueue(List<Track> tracks, int idx, String title) {
    final d = controlling;
    if (d == null || tracks.isEmpty) return;
    // ponytail: up to 200 songs around the one to play (message size).
    final start = (idx - 50).clamp(0, tracks.length);
    final part = tracks.skip(start).take(200).toList();
    send(d, 'load', {
      'title': title,
      'idx': idx - start,
      'tracks': [for (final t in part) _json(t)],
    });
  }

  void sendTracks(String cmd, List<Track> tracks) =>
      sendCommand(cmd, {'tracks': [for (final t in tracks.take(200)) _json(t)]});

  static Map<String, dynamic> _json(Track t) => trackToJson(t)..remove('lyrics');

  // ─── Connection ──────────────────────────────────────────────────────────

  bool _connecting = false;
  Future<void> _connect() async {
    if (!_on || _ws != null || _connecting) return;
    _connecting = true;
    final ws = await Account.instance.socket('/remote');
    _connecting = false;
    if (!_on) {
      ws?.close();
      return;
    }
    if (ws == null) return _retryLater();
    _ws = ws..pingInterval = const Duration(seconds: 45);
    _retries = 0;
    _lastKey = '';
    ws.listen(_onMessage,
        onDone: () => _lost(ws), onError: (_) => _lost(ws), cancelOnError: true);
  }

  void _lost(WebSocket ws) {
    if (_ws != ws) return;
    _ws = null;
    devices.value = const [];
    _retryLater();
  }

  // 5 s, 10 s, 20 s … then every 5 minutes.
  void _retryLater() {
    if (!_on) return;
    _retryTimer?.cancel();
    _retryTimer = Timer(
        Duration(seconds: min(300, 5 << min(_retries++, 6))), _connect);
  }

  void _onMessage(dynamic raw) {
    final Map<String, dynamic> m;
    try {
      m = jsonDecode(raw as String) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    switch (m['t']) {
      case 'hello':
        _myId = m['id'] as String?;
        _sendState();
      case 'devices':
        final now = m['now'];
        if (now is num) {
          _clockOffset = now.toInt() - DateTime.now().millisecondsSinceEpoch;
        }
        devices.value = [
          for (final d in (m['devices'] as List? ?? const []))
            if (d is Map<String, dynamic> && d['id'] != _myId)
              RemoteDevice.fromJson(d, clockOffset: _clockOffset)
        ];
        final t = target.value;
        if (t != null && controlling == null) {
          target.value = null;
          SnackbarService.showMessage('Your other phone went offline');
        }
      case 'cmd':
        _run(m);
    }
  }

  // ─── Commands from another phone ─────────────────────────────────────────

  Future<void> _run(Map<String, dynamic> m) async {
    final p = _player;
    if (p == null) return;
    // Family link: the owner plays for this phone ("Arnav played … for you").
    final family = m['family'] == true;
    final who = '${m['who'] ?? ''}'.trim();
    final from = family && who.isNotEmpty
        ? who
        : (m['from'] as String?) ?? 'Your other phone';
    List<Track> tracks() {
      final list = [
        for (final t in (m['tracks'] as List? ?? const []))
          if (t is Map) trackFromJson(t.cast<String, dynamic>())
      ];
      // Songs sent through the family link don't count as hers.
      if (family) MomPlays.familyIds.addAll(list.map((t) => t.id));
      return list;
    }

    int n(String k) => (m[k] as num?)?.toInt() ?? 0;
    const you = kMomEdition ? 'for you, mummy' : 'for you';
    void say(String text) => SnackbarService.showMessage(text);
    switch (m['cmd']) {
      case 'play':
        await p.play();
        say('Playing, from $from');
      case 'pause':
        await p.pause();
        say('Paused from $from');
      case 'next':
        await p.skipToNext();
        say('$from skipped to the next song');
      case 'prev':
        await p.skipToPrevious();
        say('$from went back a song');
      case 'seek':
        await p.seek(Duration(milliseconds: n('pos')));
      case 'volume':
        await MediaVolume.set(n('vol'));
        say('$from set the volume to ${n('vol')}%');
      case 'load':
        final list = tracks();
        if (list.isEmpty) return;
        final idx = n('idx').clamp(0, list.length - 1);
        await p.loadPlaylist(
            Playlist(tracks: list, title: (m['title'] as String?) ?? from),
            idx: idx,
            doPlay: true);
        say(family
            ? '$from played ${list[idx].title} $you'
            : 'Playing ${list[idx].title}, sent from $from');
      case 'add':
        final list = tracks();
        await p.addQueueTracks(list);
        if (list.isNotEmpty) say('$from added ${list.first.title} to the queue');
      case 'playNext':
        final list = tracks();
        for (final t in list.reversed) {
          await p.addPlayNextTrack(t);
        }
        if (list.isNotEmpty) say('${list.first.title} plays next ($from)');
      case 'controlled':
        say(family
            ? '$from is playing songs $you'
            : '$from is controlling your music');
      case 'handoff':
        // Send our songs to the phone that asked, then go quiet.
        final queue = p.queueTracks;
        final to = m['fromId'];
        if (queue.isEmpty || to is! String) return;
        final idx = p.currentQueueIndex.clamp(0, queue.length - 1);
        final start = (idx - 50).clamp(0, queue.length);
        _ws?.add(jsonEncode({
          't': 'cmd',
          'to': to,
          'cmd': 'take',
          'title': p.queueTitle.valueOrNull ?? '',
          'idx': idx - start,
          'pos': p.playbackState.value.position.inMilliseconds,
          'tracks': [for (final t in queue.skip(start).take(200)) _json(t)],
        }));
        await p.pause();
        say('Your music moved to $from');
      case 'take':
        final list = tracks();
        if (list.isEmpty) return;
        await p.playTracksAt(list, n('idx').clamp(0, list.length - 1),
            title: (m['title'] as String?) ?? from,
            position: Duration(milliseconds: n('pos')));
        say('Moved here from $from');
    }
  }

  // ─── This phone's state ──────────────────────────────────────────────────

  String _lastKey = '';
  int _lastPos = 0, _lastAt = 0;
  bool _lastPlaying = false;

  Future<void> _sendState() async {
    final ws = _ws, p = _player;
    if (ws == null || _myId == null || p == null) return;
    final item = p.mediaItem.valueOrNull;
    final ps = p.playbackState.value;
    final vol = await MediaVolume.get() ?? 0;
    final art = item?.artUri?.toString() ?? '';
    final pos = ps.position.inMilliseconds;
    final now = DateTime.now().millisecondsSinceEpoch;
    final key = jsonEncode([item?.id, ps.playing, vol, item?.duration?.inMilliseconds]);
    // Same song, state and volume, and the position is where it should be:
    // nothing to send.
    final expected = _lastPos + (_lastPlaying ? now - _lastAt : 0);
    if (key == _lastKey && (pos - expected).abs() < 2500) return;
    _lastKey = key;
    _lastPos = pos;
    _lastAt = now;
    _lastPlaying = ps.playing;
    ws.add(jsonEncode({
      't': 'state',
      'state': {
        'title': item?.title ?? '',
        'artist': item?.artist ?? '',
        // A downloaded song's cover is a file on this phone: no use there.
        'art': art.startsWith('http') ? art : '',
        'playing': ps.playing,
        'pos': pos,
        'dur': item?.duration?.inMilliseconds ?? 0,
        'vol': vol,
      }
    }));
  }
}
