// Recently played songs: a song streamed start to finish (no skipping ahead)
// is kept, up to 300 MB; the least recently played go first. Played again,
// it comes from the phone and uses no data.
//
// How: the player streams through a tiny server on this phone (127.0.0.1
// only, secret random links), which passes the bytes on at the player's own
// pace and saves a copy. mpv can't record by itself (the Android audio
// libmpv has no muxers).
//
// YouTube songs are HLS (a playlist of ~6 s pieces) and the Android audio
// libmpv has no HLS reader. YouTube sends each piece whole, without a size
// and ignoring Range, so for those the server fetches all the pieces at once
// (~0.7 s for a 3 MB song on 4G), joins them into one ADTS AAC file and serves
// that, so mpv plays and seeks it like any file (FFmpeg's aac reader skips the
// ID3 tag at the start of each piece).

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'dart:math' show Random, max, min;

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class SongCache {
  SongCache.at(this._dir, {this.maxBytes = 300 << 20});

  static SongCache? _instance;

  static Future<SongCache> get instance async => _instance ??= SongCache.at(
      Directory(p.join((await getApplicationCacheDirectory()).path, 'songs')));

  /// Off for this run when the player couldn't use the server on this phone.
  static bool disabled = false;

  final Directory _dir;
  final int maxBytes;
  HttpServer? _server;
  final _links = LinkedHashMap<String, _Link>();
  final _asked = <String>{};
  final _rand = Random.secure();

  File _file(String trackId) => File(
      p.join(_dir.path, '${sha1.convert(utf8.encode(trackId))}.song'));

  /// The saved copy of [trackId], marked as just played; null if none.
  File? lookup(String trackId) {
    final f = _file(trackId);
    if (!f.existsSync()) return null;
    try {
      f.setLastModifiedSync(DateTime.now());
    } catch (_) {}
    return f;
  }

  /// A link on this phone that streams [upstream] (with [headers]) and saves
  /// it for [trackId] when it is read to the end.
  Future<Uri> tee(
      String trackId, Uri upstream, Map<String, String>? headers) async {
    final server = _server ??= await _start();
    final token = [
      for (var i = 0; i < 16; i++) _rand.nextInt(256).toRadixString(16)
    ].join('-');
    _links[token] = _Link(trackId, upstream, headers ?? const {});
    if (_links.length > 64) _links.remove(_links.keys.first);
    return Uri(
        scheme: 'http', host: '127.0.0.1', port: server.port, path: '/$token');
  }

  /// Like [tee] for an HLS media playlist: the link serves its pieces joined.
  Future<Uri> teeHls(String trackId, Uri playlist) async {
    final link = await tee(trackId, playlist, null);
    _links[link.path.substring(1)]!.hls = true;
    return link;
  }

  /// Whether the player ever reached [link] (false: it couldn't connect).
  bool wasAsked(Uri link) => _asked.contains(link.path.substring(1));

  Future<HttpServer> _start() async {
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    s.listen((r) => unawaited(_serve(r)));
    return s;
  }

  Future<void> _serve(HttpRequest req) async {
    final token = req.uri.path.substring(1);
    final link = _links[token];
    final res = req.response;
    if (link == null) {
      res.statusCode = HttpStatus.notFound;
      await res.close();
      return;
    }
    _asked.add(token);
    if (link.hls) return _serveHls(req, link, token);
    final client = HttpClient()..autoUncompress = false;
    IOSink? part;
    File? partFile;
    var ok = false;
    try {
      final up = await client.openUrl(req.method, link.upstream);
      req.headers.forEach((k, v) {
        if (const {'host', 'connection', 'accept-encoding'}.contains(k)) {
          return;
        }
        up.headers.set(k, v);
      });
      link.headers.forEach(up.headers.set);
      final upRes = await up.close();

      res.statusCode = upRes.statusCode;
      res.contentLength = upRes.contentLength;
      for (final h in const ['content-type', 'content-range', 'accept-ranges']) {
        final v = upRes.headers.value(h);
        if (v != null) res.headers.set(h, v);
      }

      // Saved only when this request is the whole song from its start.
      final range = req.headers.value('range')?.replaceAll(' ', '');
      // Never a playlist (HLS): its links expire, so a saved copy would
      // break the song a few hours later.
      final playlist =
          upRes.headers.contentType?.mimeType.contains('mpegurl') ?? false;
      final whole = req.method == 'GET' &&
          !playlist &&
          upRes.contentLength > 0 &&
          (upRes.statusCode == HttpStatus.ok ||
              (upRes.statusCode == HttpStatus.partialContent &&
                  (range == null || range == 'bytes=0-')));
      if (whole) {
        await _dir.create(recursive: true);
        partFile = File('${_file(link.trackId).path}.$token.part');
        part = partFile.openWrite();
      }
      var got = 0;
      // addStream reads the source only as fast as the player reads, and
      // stops it when the player hangs up (skip, seek, stop).
      await res.addStream(upRes.map((chunk) {
        part?.add(chunk);
        got += chunk.length;
        return chunk;
      }));
      await res.close();
      ok = whole && got == upRes.contentLength;
    } catch (e) {
      log('Stream ended early: $e', name: 'SongCache');
      try {
        await res.close();
      } catch (_) {}
    } finally {
      client.close(force: true);
      await _keep(link, part, partFile, ok);
    }
  }

  /// Keeps the copy written to [partFile] when [ok], else drops it.
  Future<void> _keep(_Link link, IOSink? part, File? partFile, bool ok) async {
    await part?.close();
    if (partFile == null) return;
    try {
      if (ok) {
        final done = _file(link.trackId);
        if (done.existsSync()) done.deleteSync();
        partFile.renameSync(done.path);
        _trim();
      } else {
        partFile.deleteSync();
      }
    } catch (e) {
      log('Saving failed: $e', name: 'SongCache');
    }
  }

  Future<void> _serveHls(HttpRequest req, _Link link, String token) async {
    final res = req.response;
    try {
      final file = await (link.joined ??= _joinHls(link, token)
        ..catchError((Object _) {
          link.joined = null; // the next request tries again
          return File('');
        }));
      final total = await file.length();
      final asked = req.headers.value('range');
      final range = byteRange(asked, total);
      res.headers.contentType = ContentType('audio', 'aac');
      res.headers.set('accept-ranges', 'bytes');
      if (range == null) {
        res.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        res.headers.set('content-range', 'bytes */$total');
        await res.close();
        return;
      }
      final (start, end) = range;
      res.statusCode = asked == null ? HttpStatus.ok : HttpStatus.partialContent;
      if (asked != null) res.headers.set('content-range', 'bytes $start-$end/$total');
      res.contentLength = end - start + 1;
      if (req.method == 'HEAD') {
        await res.close();
        return;
      }
      var got = 0;
      await res.addStream(file.openRead(start, end + 1).map((c) {
        got += c.length;
        return c;
      }));
      await res.close();
      // Kept, like any song, once it was played from the start to the end.
      if (start == 0 && end == total - 1 && got == total) {
        final done = _file(link.trackId);
        if (done.existsSync()) done.deleteSync();
        file.copySync(done.path);
        _trim();
      }
    } catch (e) {
      log('HLS song failed: $e', name: 'SongCache');
      try {
        res.statusCode = HttpStatus.badGateway; // throws once bytes were sent
      } catch (_) {}
      try {
        await res.close();
      } catch (_) {}
    }
  }

  /// All of [link]'s pieces fetched at once and joined into one file. Only
  /// the few newest joined files are kept (a song being played or preloaded).
  Future<File> _joinHls(_Link link, String token) async {
    final client = HttpClient();
    try {
      final bytes = await fetchHlsSong(client, link.upstream);
      await _dir.create(recursive: true);
      final f = File('${_file(link.trackId).path}.$token.hls');
      await f.writeAsBytes(bytes, flush: true);
      final joined = _dir
          .listSync()
          .whereType<File>()
          .where((x) => x.path.endsWith('.hls'))
          .toList()
        ..sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
      for (final old in joined.skip(4)) {
        try {
          old.deleteSync();
        } catch (_) {}
      }
      return f;
    } finally {
      client.close(force: true);
    }
  }

  /// Least recently played first, until the cache fits in [maxBytes].
  void _trim() {
    final files = _dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.song'))
        .map((f) => (f, f.statSync()))
        .toList()
      ..sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    var total = files.fold<int>(0, (s, f) => s + f.$2.size);
    for (final (f, st) in files) {
      if (total <= maxBytes) break;
      try {
        f.deleteSync();
        total -= st.size;
      } catch (_) {}
    }
  }
}

class _Link {
  _Link(this.trackId, this.upstream, this.headers);
  final String trackId;
  final Uri upstream;
  final Map<String, String> headers;
  bool hls = false;

  /// The HLS song joined into one file, fetched once per link.
  Future<File>? joined;
}

/// The (start, end) bytes a Range header asks for in [total] bytes; the
/// whole when there's none; null when it's past the end.
(int, int)? byteRange(String? header, int total) {
  final m = RegExp(r'bytes=(\d*)-(\d*)').firstMatch(header?.replaceAll(' ', '') ?? '');
  if (m == null) return total > 0 ? (0, total - 1) : null;
  final a = int.tryParse(m[1]!), b = int.tryParse(m[2]!);
  final start = a ?? (b == null ? 0 : max(0, total - b));
  final end = a == null ? total - 1 : min(b ?? total - 1, total - 1);
  return start <= end && start < total ? (start, end) : null;
}

/// The HLS media playlist at [playlist] as one file: every piece fetched,
/// [parallel] at a time, two tries each, joined in order.
Future<List<int>> fetchHlsSong(HttpClient client, Uri playlist,
    {int parallel = 12,
    Duration pieceTimeout = const Duration(seconds: 8)}) async {
  // A piece is ~100 KB: one that stalls is asked for again instead of
  // leaving the song "loading" at 0:00 for ever (the 13 Dec silent video).
  Future<List<int>> once(Uri u) async {
    final r = await _getChecked(client, u, playlist);
    if (r.statusCode != HttpStatus.ok) {
      await r.drain<void>();
      throw HttpException('HTTP ${r.statusCode}', uri: u);
    }
    return (await r.toList()).expand((c) => c).toList();
  }

  Future<List<int>> get(Uri u) async {
    for (var attempt = 1;; attempt++) {
      try {
        return await once(u).timeout(pieceTimeout);
      } catch (_) {
        if (attempt == 3) rethrow;
      }
    }
  }

  final text = utf8.decode(await get(playlist));
  final urls = [
    for (final l in LineSplitter.split(text))
      if (l.trim().isNotEmpty && !l.startsWith('#')) playlist.resolve(l.trim())
  ];
  if (urls.isEmpty) throw HttpException('empty playlist', uri: playlist);
  final bad = urls.where((u) => !hlsPieceAllowed(u, playlist));
  if (bad.isNotEmpty) throw HttpException('piece not allowed', uri: bad.first);
  final pieces = List<List<int>>.filled(urls.length, const []);
  var next = 0;
  Future<void> worker() async {
    while (next < urls.length) {
      final i = next++;
      pieces[i] = await get(urls[i]);
    }
  }

  await Future.wait([for (var w = 0; w < min(parallel, urls.length); w++) worker()]);
  return [for (final p in pieces) ...p];
}

/// A playlist may not send JARX's server to this phone or the home network:
/// its pieces must be http(s) on the playlist's own site (for YouTube,
/// *.googlevideo.com), never a bare IP unless the playlist's is the same.
bool hlsPieceAllowed(Uri piece, Uri playlist) {
  if (piece.scheme != 'https' && piece.scheme != 'http') return false;
  // ponytail: last two labels; "co.uk"-style sites would need a suffix list
  String site(String host) {
    var h = host.toLowerCase();
    if (h.endsWith('.')) h = h.substring(0, h.length - 1);
    if (InternetAddress.tryParse(h) != null) return h;
    final p = h.split('.');
    return p.length < 2 ? h : p.sublist(p.length - 2).join('.');
  }

  return piece.host.isNotEmpty && site(piece.host) == site(playlist.host);
}

/// GET [u] following at most 3 redirects, each checked like a piece.
Future<HttpClientResponse> _getChecked(HttpClient client, Uri u, Uri playlist) async {
  for (var hop = 0;; hop++) {
    final req = await client.getUrl(u)..followRedirects = false;
    final r = await req.close();
    if (!r.isRedirect) return r;
    await r.drain<void>();
    final to = r.headers.value('location');
    final next = to == null ? null : u.resolve(to);
    if (hop == 3 || next == null || !hlsPieceAllowed(next, playlist)) {
      throw HttpException('redirect not allowed', uri: next ?? u);
    }
    u = next;
  }
}
