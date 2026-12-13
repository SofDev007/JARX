// Recently played songs: a song streamed start to finish (no skipping ahead)
// is kept, up to 300 MB; the least recently played go first. Played again,
// it comes from the phone and uses no data.
//
// How: the player streams through a tiny server on this phone (127.0.0.1
// only, secret random links), which passes the bytes on at the player's own
// pace and saves a copy. mpv can't record by itself (the Android audio
// libmpv has no muxers).
//
// YouTube songs are HLS (a playlist of ~3-7 s pieces) and the Android audio
// libmpv has no HLS reader: for those the server builds a Matroska file on
// the fly from the pieces (see hls_mkv.dart), so mpv starts at once, knows
// the length and seeks straight to any piece.

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'dart:math' show Random, max, min;

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'hls_mkv.dart';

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
    if (link.hls) return _serveHls(req, link);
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

  Future<void> _serveHls(HttpRequest req, _Link link) async {
    final res = req.response;
    try {
      final mkv = await _openHls(link);
      final total = mkv.total;
      final asked = req.headers.value('range');
      final range = byteRange(asked, total);
      res.headers.contentType = ContentType('video', 'x-matroska');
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
      await res.addStream(mkv.read(start, end).map((c) {
        got += c.length;
        return c;
      }));
      await res.close();
      // Kept, like any song, once it was played from the start to the end:
      // as plain AAC, without the Matroska padding.
      if (start == 0 && end == total - 1 && got == total) {
        await _dir.create(recursive: true);
        final part = File('${_file(link.trackId).path}.part');
        await part.writeAsBytes(await mkv.adts(), flush: true);
        final done = _file(link.trackId);
        if (done.existsSync()) done.deleteSync();
        part.renameSync(done.path);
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

  /// [link]'s Matroska file, opened once (again after a failure). Only the
  /// two newest HLS songs keep their pieces in memory (the one playing and
  /// the next, preloaded).
  Future<HlsMkv> _openHls(_Link link) {
    final had = link.mkv;
    if (had != null) return had;
    final f = HlsMkv.open(_hlsClient, link.upstream);
    f.then((_) {}, onError: (Object _) {
      link.mkv = null; // the next request tries again
    });
    _recentHls
      ..remove(link)
      ..add(link);
    while (_recentHls.length > 2) {
      _recentHls.removeAt(0).mkv = null;
    }
    return link.mkv = f;
  }

  final _hlsClient = HttpClient();
  final _recentHls = <_Link>[];

  /// Least recently played first, until the cache fits in [maxBytes].
  void _trim() {
    // Joined files from builds before 63 (HLS songs are no longer joined).
    for (final f in _dir.listSync().whereType<File>()) {
      if (f.path.endsWith('.hls')) {
        try {
          f.deleteSync();
        } catch (_) {}
      }
    }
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

  /// The HLS song as Matroska, opened once per link.
  Future<HlsMkv>? mkv;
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
