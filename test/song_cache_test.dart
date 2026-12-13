// The song cache keeps a song only when the player read all of it.
//
// Run with: flutter test test/song_cache_test.dart

import 'dart:io';

import 'package:Bloomee/services/player/song_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late HttpServer source;
  late Directory dir;
  final song = List<int>.generate(200000, (i) => i % 251);
  final seen = <String?>[];
  final pieces = [song.sublist(0, 70000), song.sublist(70000, 150000), song.sublist(150000)];

  var stalls = 0;

  setUp(() async {
    stalls = 0;
    seen.clear();
    dir = await Directory.systemTemp.createTemp('songcache');
    source = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    source.listen((req) async {
      seen.add(req.headers.value('x-plugin'));
      if (req.uri.path == '/big') {
        // A real-size song (16 MB), sent piece by piece.
        req.response.contentLength = 256 * 65536;
        final piece = List<int>.filled(65536, 7);
        try {
          for (var i = 0; i < 256; i++) {
            req.response.add(piece);
            await req.response.flush();
          }
          await req.response.close();
        } catch (_) {}
        return;
      }
      // A YouTube-style HLS song: 3 pieces of different sizes.
      if (req.uri.path == '/hls.m3u8') {
        req.response.write('#EXTM3U\n#EXT-X-TARGETDURATION:7\n'
            '#EXTINF:6.0,\np/0\n#EXTINF:6.0,\n'
            'http://127.0.0.1:${source.port}/p/1\n#EXTINF:3.0,\np/2\n#EXT-X-ENDLIST\n');
        await req.response.close();
        return;
      }
      if (req.uri.path == '/bad.m3u8') {
        req.response.write('#EXTM3U\np/0\nhop\n#EXT-X-ENDLIST\n');
        await req.response.close();
        return;
      }
      if (req.uri.path == '/hop') {
        req.response.statusCode = HttpStatus.found;
        req.response.headers.set('location', 'http://192.168.1.1/admin');
        await req.response.close();
        return;
      }
      if (req.uri.path == '/slow.m3u8') {
        req.response.write('#EXTM3U\np/0\nstall\np/2\n#EXT-X-ENDLIST\n');
        await req.response.close();
        return;
      }
      if (req.uri.path == '/stall') {
        // Hangs the first time (a stuck YouTube piece), fine after.
        if (stalls++ == 0) return;
        req.response.add(pieces[1]);
        await req.response.close();
        return;
      }
      if (req.uri.path.startsWith('/p/')) {
        // Like YouTube: the whole piece, chunked, Range ignored.
        req.response.add(pieces[int.parse(req.uri.pathSegments.last)]);
        await req.response.close();
        return;
      }
      if (req.uri.path == '/list.m3u8') {
        req.response.headers.contentType =
            ContentType('application', 'vnd.apple.mpegurl');
        const body = '#EXTM3U\nhttps://example.com/seg0.ts\n';
        req.response.contentLength = body.length;
        req.response.write(body);
        await req.response.close();
        return;
      }
      final range = req.headers.value('range');
      final from = range == null
          ? 0
          : int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!);
      final res = req.response;
      if (range != null) {
        res.statusCode = HttpStatus.partialContent;
        res.headers
            .set('content-range', 'bytes $from-${song.length - 1}/${song.length}');
      }
      res.contentLength = song.length - from;
      res.add(song.sublist(from));
      await res.close();
    });
  });

  tearDown(() async {
    await source.close(force: true);
    await dir.delete(recursive: true);
  });

  Uri up(String name) => Uri.parse('http://127.0.0.1:${source.port}/$name');

  Future<List<int>> read(Uri link, {String? range, int? stopAfter}) async {
    final c = HttpClient();
    final req = await c.getUrl(link);
    if (range != null) req.headers.set('range', range);
    final res = await req.close();
    final got = <int>[];
    await for (final chunk in res) {
      got.addAll(chunk);
      if (stopAfter != null && got.length >= stopAfter) break;
    }
    c.close(force: true);
    return got;
  }

  // The server finishes its work just after the player has its bytes.
  Future<void> settle() => Future.delayed(const Duration(milliseconds: 200));

  test('read to the end: kept, byte for byte, with the plugin headers',
      () async {
    final cache = SongCache.at(dir);
    final link = await cache.tee('yt::a', up('a'), {'x-plugin': 'yes'});
    expect(await read(link), song);
    await settle();
    expect(cache.lookup('yt::a')!.readAsBytesSync(), song);
    expect(seen, ['yes']);
    expect(cache.wasAsked(link), isTrue);
  });

  test('from the start with "bytes=0-" counts as whole', () async {
    final cache = SongCache.at(dir);
    final link = await cache.tee('yt::b', up('b'), null);
    expect(await read(link, range: 'bytes=0-'), song);
    await settle();
    expect(cache.lookup('yt::b'), isNotNull);
  });

  // (A song short enough to pass through whole before the player hangs up
  // is complete, so it is kept; that's fine.)
  test('stopped half way: nothing kept', () async {
    final cache = SongCache.at(dir);
    final link = await cache.tee('yt::c', up('big'), null);
    await read(link, stopAfter: 100000);
    await Future.delayed(const Duration(seconds: 1));
    expect(cache.lookup('yt::c'), isNull);
    expect(dir.listSync(recursive: true).whereType<File>(), isEmpty,
        reason: 'no half file left behind');
  });

  test('skipped ahead: right bytes, nothing kept', () async {
    final cache = SongCache.at(dir);
    final link = await cache.tee('yt::d', up('d'), null);
    expect(await read(link, range: 'bytes=5000-'), song.sublist(5000));
    await settle();
    expect(cache.lookup('yt::d'), isNull);
  });

  test('over the limit: the least recently played go first', () async {
    final cache = SongCache.at(dir, maxBytes: song.length * 2);
    for (final id in ['1', '2']) {
      await read(await cache.tee(id, up(id), null));
      await settle();
    }
    // "1" played again: "2" is now the oldest.
    await Future.delayed(const Duration(milliseconds: 1100));
    expect(cache.lookup('1'), isNotNull);
    await read(await cache.tee('3', up('3'), null));
    await settle();
    expect(cache.lookup('2'), isNull);
    expect(cache.lookup('1'), isNotNull);
    expect(cache.lookup('3'), isNotNull);
  });

  test('an HLS playlist passes through but is never kept', () async {
    final cache = SongCache.at(dir);
    final link = await cache.tee('yt::p', up('list.m3u8'), null);
    expect(String.fromCharCodes(await read(link)), startsWith('#EXTM3U'));
    await settle();
    expect(cache.lookup('yt::p'), isNull);
  });

  group('HLS joined into one stream', () {
    test('whole: the pieces in order, with the full length, then kept', () async {
      final cache = SongCache.at(dir);
      final link = await cache.teeHls('yt::h', up('hls.m3u8'));
      expect(await read(link), song);
      await settle();
      expect(cache.lookup('yt::h')!.readAsBytesSync(), song);
    });

    test('a seek across pieces gets the right bytes and length', () async {
      final cache = SongCache.at(dir);
      final link = await cache.teeHls('yt::i', up('hls.m3u8'));
      final c = HttpClient();
      final q = await c.getUrl(link);
      q.headers.set('range', 'bytes=60000-160000');
      final r = await q.close();
      expect(r.statusCode, HttpStatus.partialContent);
      expect(r.headers.value('content-range'), 'bytes 60000-160000/200000');
      expect(r.contentLength, 100001);
      expect(await r.expand((x) => x).toList(), song.sublist(60000, 160001));
      c.close(force: true);
      expect(await read(link, range: 'bytes=150000-'), song.sublist(150000));
      await settle();
      expect(cache.lookup('yt::i'), isNull, reason: 'not read from the start');
    });

    test('pieces may not point at the phone or the home network', () {
      final list = Uri.parse('https://manifest.googlevideo.com/x/index.m3u8');
      bool ok(String u) => hlsPieceAllowed(Uri.parse(u), list);
      expect(ok('https://rr3---sn-abc.googlevideo.com/seg.ts'), isTrue);
      expect(ok('https://rr1---sn-xyz.googlevideo.com./seg.ts'), isTrue);
      expect(ok('https://8.8.8.8/seg.ts'), isFalse);
      expect(ok('https://evil.example/seg.ts'), isFalse);
      expect(ok('http://127.0.0.1:8080/x'), isFalse);
      expect(ok('http://2130706433/x'), isFalse);
      expect(ok('http://localhost/x'), isFalse);
      expect(ok('http://192.168.1.1/admin'), isFalse);
      expect(ok('http://[::ffff:127.0.0.1]/x'), isFalse);
      expect(ok('file:///etc/passwd'), isFalse);
    });

    test('a piece that stalls is asked for again, not waited on for ever',
        () async {
      final c = HttpClient();
      final bytes = await fetchHlsSong(c, up('slow.m3u8'),
          pieceTimeout: const Duration(milliseconds: 300));
      c.close(force: true);
      expect(bytes, song);
      expect(stalls, 2);
    });

    test('a piece that redirects off the site fails the song', () async {
      final cache = SongCache.at(dir);
      final link = await cache.teeHls('yt::r', up('bad.m3u8'));
      final c = HttpClient();
      final r = await (await c.getUrl(link)).close();
      expect(r.statusCode, isNot(HttpStatus.ok));
      c.close(force: true);
    });

    test('ranges', () {
      expect(byteRange(null, 100), (0, 99));
      expect(byteRange('bytes=0-', 100), (0, 99));
      expect(byteRange('bytes=10-19', 100), (10, 19));
      expect(byteRange('bytes=90-500', 100), (90, 99));
      expect(byteRange('bytes=-10', 100), (90, 99));
      expect(byteRange('bytes=100-', 100), isNull);
    });
  });

  test('a made-up link gets nothing', () async {
    final cache = SongCache.at(dir);
    final link = await cache.tee('yt::e', up('e'), null);
    final c = HttpClient();
    final res = await (await c.getUrl(link.replace(path: '/guess'))).close();
    expect(res.statusCode, HttpStatus.notFound);
    c.close(force: true);
  });
}
