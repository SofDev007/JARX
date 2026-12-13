// YouTube songs and videos come as HLS: a playlist of ~3-7 s pieces of ADTS
// AAC, each sent whole (no size, Range ignored). The Android audio libmpv
// has no HLS reader, so JARX's song cache serves them as one Matroska file
// built on the fly:
//
//  - every piece gets a fixed slot of bytes, sized from its length in the
//    playlist (YouTube's AAC runs at an almost fixed rate), so the file's
//    size and where each piece sits are known before anything is fetched;
//  - a Cluster per piece (its AAC frames with their times) fills the slot,
//    the rest is a Void (padding the player skips);
//  - Cues at the end list every piece's time and place.
//
// So playback starts as soon as the first piece is in, the player knows the
// exact length, and a seek jumps straight to the right piece (raw ADTS has
// no index: the player had to read everything up to the seek point, and a
// 51-minute video never started at all because the old code joined every
// piece first).

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show max, min;
import 'dart:typed_data';

class HlsMkv {
  HlsMkv._(this._client, this._playlist, this._urls, this._starts, this._slots,
      this._sampleRate, this._adtsHeader, this._head, this._cues,
      this._clusterAt, this._seg0, this.total, this._pieceTimeout);

  final HttpClient _client;
  final Uri _playlist;
  final List<Uri> _urls;

  /// Where each piece starts, in seconds; the last entry is the length.
  final List<double> _starts;
  final List<int> _slots;
  final int _sampleRate;

  /// The first frame's ADTS header: the format, for [adts].
  final Uint8List _adtsHeader;
  final Uint8List _head, _cues;

  /// Each Cluster's place from the Segment's start; the last entry is where
  /// the Cues start.
  final List<int> _clusterAt;
  final int _seg0;
  final Duration _pieceTimeout;

  /// The whole file's size.
  final int total;

  late final List<Future<Uint8List>?> _pieces =
      List.filled(_urls.length, null);

  int get pieces => _urls.length;

  /// Reads [playlist] and its first piece (for the audio format and rate).
  static Future<HlsMkv> open(HttpClient client, Uri playlist,
      {Duration pieceTimeout = const Duration(seconds: 8)}) async {
    final text = utf8.decode(
        await _fetch(client, playlist, playlist, pieceTimeout),
        allowMalformed: true);
    final urls = <Uri>[];
    final durs = <double>[];
    double? next;
    for (final raw in LineSplitter.split(text)) {
      final l = raw.trim();
      if (l.startsWith('#EXTINF:')) {
        next = double.tryParse(l.substring(8).split(',').first.trim());
      } else if (l.isNotEmpty && !l.startsWith('#')) {
        urls.add(playlist.resolve(l));
        durs.add(next ?? 6);
        next = null;
      }
    }
    if (urls.isEmpty) throw HttpException('empty playlist', uri: playlist);
    // A playlist is the plugin's word: a length that isn't a sane number
    // would make huge slots (or none), so such a playlist is refused.
    if (urls.length > maxPieces ||
        durs.any((d) => !d.isFinite || d <= 0 || d > maxPieceSeconds)) {
      throw HttpException('bad playlist', uri: playlist);
    }
    final bad = urls.where((u) => !hlsPieceAllowed(u, playlist));
    if (bad.isNotEmpty) throw HttpException('piece not allowed', uri: bad.first);

    final first = await _fetch(client, urls[0], playlist, pieceTimeout);
    final frames = adtsFrames(first);
    if (frames.isEmpty) throw HttpException('not ADTS AAC', uri: urls[0]);
    final h = frames.first.header;
    final profile = (h[2] >> 6) + 1;
    final rateIndex = (h[2] >> 2) & 15;
    final channels = ((h[2] & 1) << 2) | (h[3] >> 6);
    const rates = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050,
        16000, 12000, 11025, 8000, 7350];
    if (rateIndex >= rates.length) {
      throw HttpException('bad AAC header', uri: urls[0]);
    }
    final sampleRate = rates[rateIndex];
    final config = Uint8List.fromList([
      (profile << 3) | (rateIndex >> 1),
      ((rateIndex & 1) << 7) | (channels << 3),
    ]);

    // Slots: 1.5x the first piece's rate, plus room for the Cluster's own
    // bytes. ponytail: a piece far louder than the first (over 1.5x) loses
    // its last frames; measure more pieces first if that is ever heard.
    final firstBytes = frames.fold<int>(0, (s, f) => s + f.data.length + 9);
    final perSecond =
        (firstBytes / max(durs[0], 0.5)).clamp(2000.0, maxBytesPerSecond) * 1.5;
    final slots = [for (final d in durs) (d * perSecond).ceil() + 256];
    final starts = <double>[0];
    for (final d in durs) {
      starts.add(starts.last + d);
    }

    final info = _el(_info, [
      ..._uint(_timecodeScale, 1000000),
      ..._el(_duration, _float(starts.last * 1000)),
      ..._el(_muxingApp, utf8.encode('JARX')),
      ..._el(_writingApp, utf8.encode('JARX')),
    ]);
    final tracks = _el(_tracks, _el(_trackEntry, [
      ..._uint(_trackNumber, 1),
      ..._uint(_trackUid, 1),
      ..._uint(_trackType, 2),
      ..._el(_codecId, utf8.encode('A_AAC')),
      ..._el(_codecPrivate, config),
      ..._el(_audio, [
        ..._el(_samplingFrequency, _float(sampleRate.toDouble())),
        ..._uint(_channels, channels),
      ]),
    ]));
    // The SeekHead's size doesn't depend on its numbers (all 8 bytes).
    final seekHeadSize = _seekHead(0, 0, 0).length;
    final clusterAt = <int>[seekHeadSize + info.length + tracks.length];
    for (final s in slots) {
      clusterAt.add(clusterAt.last + s);
    }
    final cues = _el(_cuesId, [
      for (var k = 0; k < urls.length; k++)
        ..._el(_cuePoint, [
          ..._uint(_cueTime, (starts[k] * 1000).round()),
          ..._el(_cueTrackPositions, [
            ..._uint(_cueTrack, 1),
            ..._uint(_cueClusterPosition, clusterAt[k]),
          ]),
        ]),
    ]);
    final ebml = _el(_ebml, [
      ..._uint(_ebmlVersion, 1),
      ..._uint(_ebmlReadVersion, 1),
      ..._uint(_ebmlMaxIdLength, 4),
      ..._uint(_ebmlMaxSizeLength, 8),
      ..._el(_docType, utf8.encode('matroska')),
      ..._uint(_docTypeVersion, 4),
      ..._uint(_docTypeReadVersion, 2),
    ]);
    final segment = [..._segment, ..._size(clusterAt.last + cues.length)];
    final head = Uint8List.fromList([
      ...ebml,
      ...segment,
      ..._seekHead(seekHeadSize, seekHeadSize + info.length, clusterAt.last),
      ...info,
      ...tracks,
    ]);
    final seg0 = ebml.length + segment.length;
    final mkv = HlsMkv._(client, playlist, urls, starts, slots, sampleRate,
        Uint8List.fromList(h), head, Uint8List.fromList(cues), clusterAt, seg0,
        seg0 + clusterAt.last + cues.length,
        pieceTimeout);
    mkv._pieces[0] = Future.value(mkv._cluster(0, frames));
    return mkv;
  }

  /// The file's bytes [start] to [end] (inclusive). Pieces are fetched
  /// [ahead] at a time in front of the one being sent.
  Stream<List<int>> read(int start, int end, {int ahead = 12}) async* {
    var at = start;
    if (at < _head.length) {
      final stop = min(_head.length, end + 1);
      yield _head.sublist(at, stop);
      at = stop;
    }
    final clustersEnd = _seg0 + _clusterAt.last;
    if (at <= end && at < clustersEnd) {
      var k = _pieceAt(at - _seg0);
      while (at <= end && k < pieces) {
        for (var j = k; j < min(k + ahead, pieces); j++) {
          _piece(j);
        }
        final c = await _piece(k);
        final from = at - _seg0 - _clusterAt[k];
        final stop = min(c.length, end + 1 - _seg0 - _clusterAt[k]);
        yield c.sublist(from, stop);
        at += stop - from;
        k++;
      }
    }
    if (at <= end) {
      yield _cues.sublist(at - clustersEnd, end + 1 - clustersEnd);
    }
  }

  /// The plain AAC song (all pieces' ADTS frames in order), once every
  /// piece has been fetched: what the song cache keeps.
  Future<List<int>> adts() async {
    final out = BytesBuilder(copy: false);
    for (var k = 0; k < pieces; k++) {
      final c = await _piece(k);
      for (final f in clusterFrames(c, _adtsHeader)) {
        out.add(f);
      }
    }
    return out.takeBytes();
  }

  int _pieceAt(int segmentOffset) {
    var lo = 0, hi = pieces - 1;
    while (lo < hi) {
      final mid = (lo + hi + 1) >> 1;
      if (_clusterAt[mid] <= segmentOffset) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    }
    return lo;
  }

  Future<Uint8List> _piece(int k) {
    final had = _pieces[k];
    if (had != null) return had;
    final f = () async {
      final bytes = await _fetch(_client, _urls[k], _playlist, _pieceTimeout);
      return _cluster(k, adtsFrames(bytes));
    }();
    f.catchError((Object _) {
      _pieces[k] = null; // asked again by the next request
      return Uint8List(0);
    });
    return _pieces[k] = f;
  }

  /// Piece [k] as a Cluster exactly [_slots][k] bytes long.
  Uint8List _cluster(int k, List<AdtsFrame> frames) {
    final time = (_starts[k] * 1000).round();
    var keep = frames.length;
    while (true) {
      final blocks = <int>[
        for (var i = 0; i < keep; i++)
          ..._el(_simpleBlock, [
            0x81, // track 1
            ..._int16((i * 1024000 / _sampleRate).round()),
            0x80, // keyframe
            ...frames[i].data,
          ], sizeBytes: 4),
      ];
      // A 1-byte gap can't hold a Void: the time takes 7 bytes instead.
      var body = [..._uint(_timecode, time), ...blocks];
      var gap = _slots[k] - 12 - body.length;
      if (gap == 1) {
        body = [..._uint(_timecode, time, bytes: 7), ...blocks];
        gap = 2;
      }
      if (gap >= 0) {
        if (gap >= 9) {
          body.addAll([_void, ..._size(gap - 9), ...Uint8List(gap - 9)]);
        } else if (gap >= 2) {
          body.addAll([_void, ..._size(0, bytes: gap - 1)]);
        }
        return Uint8List.fromList([..._cluster0, ..._size(body.length), ...body]);
      }
      if (keep == 0) throw StateError('piece $k has no room in its slot');
      keep--; // ponytail: too big for its slot, see the slot sizes above
    }
  }
}

/// Limits on what a playlist may ask for: 20 000 pieces of up to 60 s
/// (over 300 hours), at up to 64 KB/s (AAC tops out near 40 KB/s). A slot is
/// then at most ~6 MB.
const maxPieces = 20000;
const maxPieceSeconds = 60.0;
const maxBytesPerSecond = 64000.0;

class AdtsFrame {
  AdtsFrame(this.header, this.data);
  final Uint8List header, data;
}

/// The ADTS frames of one HLS piece, after its ID3 tag if it has one.
List<AdtsFrame> adtsFrames(Uint8List p) {
  var i = 0;
  if (p.length >= 10 && p[0] == 0x49 && p[1] == 0x44 && p[2] == 0x33) {
    i = 10 + ((p[6] << 21) | (p[7] << 14) | (p[8] << 7) | p[9]);
  }
  final out = <AdtsFrame>[];
  while (i + 7 <= p.length && p[i] == 0xFF && (p[i + 1] & 0xF0) == 0xF0) {
    final n = ((p[i + 3] & 3) << 11) | (p[i + 4] << 3) | (p[i + 5] >> 5);
    final headerLen = (p[i + 1] & 1) == 1 ? 7 : 9;
    if (n < headerLen || i + n > p.length) break;
    out.add(AdtsFrame(Uint8List.sublistView(p, i, i + headerLen),
        Uint8List.sublistView(p, i + headerLen, i + n)));
    i += n;
  }
  return out;
}

/// A Cluster's AAC frames back as ADTS, with [header]'s format (what
/// [HlsMkv.adts] keeps).
Iterable<List<int>> clusterFrames(Uint8List c, Uint8List header) sync* {
  var i = 12; // Cluster ID + 8-byte size
  while (i < c.length) {
    final id = c[i];
    final (size, sizeLen) = _readSize(c, i + 1);
    final start = i + 1 + sizeLen;
    if (id == 0xA3) {
      final data = c.sublist(start + 4, start + size);
      final n = data.length + 7;
      yield [
        header[0],
        header[1] | 1, // no CRC
        header[2],
        (header[3] & 0xFC) | (n >> 11),
        (n >> 3) & 0xFF,
        ((n & 7) << 5) | (header[5] & 0x1F),
        header[6],
        ...data,
      ];
    }
    i = start + size;
  }
}

(int, int) _readSize(Uint8List b, int i) {
  var len = 1;
  while (len <= 8 && (b[i] & (0x80 >> (len - 1))) == 0) {
    len++;
  }
  var v = b[i] & ((0x80 >> (len - 1)) - 1);
  for (var j = 1; j < len; j++) {
    v = (v << 8) | b[i + j];
  }
  return (v, len);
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

/// [u]'s body. A piece is ~100 KB: one that stalls is asked for again (3
/// tries, [timeout] each) instead of leaving the song loading for ever.
Future<Uint8List> _fetch(
    HttpClient client, Uri u, Uri playlist, Duration timeout) async {
  for (var attempt = 1;; attempt++) {
    try {
      return await () async {
        final r = await _getChecked(client, u, playlist);
        if (r.statusCode != HttpStatus.ok) {
          await r.drain<void>();
          throw HttpException('HTTP ${r.statusCode}', uri: u);
        }
        final b = BytesBuilder(copy: false);
        await r.forEach(b.add);
        return b.takeBytes();
      }()
          .timeout(timeout);
    } catch (_) {
      if (attempt == 3) rethrow;
    }
  }
}

/// GET [u] following at most 3 redirects, each checked like a piece.
Future<HttpClientResponse> _getChecked(
    HttpClient client, Uri u, Uri playlist) async {
  for (var hop = 0;; hop++) {
    final req = await client.getUrl(u)..followRedirects = false;
    final r = await req.close();
    if (!r.isRedirect) return r;
    await r.drain<void>();
    final to = r.headers.value(HttpHeaders.locationHeader);
    final next = to == null ? null : u.resolve(to);
    if (hop >= 3 || next == null || !hlsPieceAllowed(next, playlist)) {
      throw HttpException('redirect not allowed', uri: next ?? u);
    }
    u = next;
  }
}

// --- Matroska (EBML) writing: just what's needed above. ---

List<int> _size(int n, {int bytes = 8}) => bytes == 1
    ? [0x80 | n]
    : [
        (1 << (8 - bytes)) | (n >> (8 * (bytes - 1))),
        for (var i = bytes - 2; i >= 0; i--) (n >> (8 * i)) & 0xFF,
      ];

List<int> _el(List<int> id, List<int> payload, {int sizeBytes = 8}) =>
    [...id, ..._size(payload.length, bytes: sizeBytes), ...payload];

List<int> _uint(List<int> id, int v, {int bytes = 8}) =>
    _el(id, [for (var i = bytes - 1; i >= 0; i--) (v >> (8 * i)) & 0xFF],
        sizeBytes: 1);

List<int> _float(double v) =>
    (ByteData(8)..setFloat64(0, v)).buffer.asUint8List();

List<int> _int16(int v) => [(v >> 8) & 0xFF, v & 0xFF];

List<int> _seekHead(int info, int tracks, int cues) {
  List<int> seek(List<int> id, int at) => _el(_seek, [
        ..._el(_seekId, id, sizeBytes: 1),
        ..._uint(_seekPosition, at),
      ]);
  return _el(_seekHeadId,
      [...seek(_info, info), ...seek(_tracks, tracks), ...seek(_cuesId, cues)]);
}

const _ebml = [0x1A, 0x45, 0xDF, 0xA3];
const _ebmlVersion = [0x42, 0x86];
const _ebmlReadVersion = [0x42, 0xF7];
const _ebmlMaxIdLength = [0x42, 0xF2];
const _ebmlMaxSizeLength = [0x42, 0xF3];
const _docType = [0x42, 0x82];
const _docTypeVersion = [0x42, 0x87];
const _docTypeReadVersion = [0x42, 0x85];
const _segment = [0x18, 0x53, 0x80, 0x67];
const _seekHeadId = [0x11, 0x4D, 0x9B, 0x74];
const _seek = [0x4D, 0xBB];
const _seekId = [0x53, 0xAB];
const _seekPosition = [0x53, 0xAC];
const _info = [0x15, 0x49, 0xA9, 0x66];
const _timecodeScale = [0x2A, 0xD7, 0xB1];
const _duration = [0x44, 0x89];
const _muxingApp = [0x4D, 0x80];
const _writingApp = [0x57, 0x41];
const _tracks = [0x16, 0x54, 0xAE, 0x6B];
const _trackEntry = [0xAE];
const _trackNumber = [0xD7];
const _trackUid = [0x73, 0xC5];
const _trackType = [0x83];
const _codecId = [0x86];
const _codecPrivate = [0x63, 0xA2];
const _audio = [0xE1];
const _samplingFrequency = [0xB5];
const _channels = [0x9F];
const _cluster0 = [0x1F, 0x43, 0xB6, 0x75];
const _timecode = [0xE7];
const _simpleBlock = [0xA3];
const _void = 0xEC;
const _cuesId = [0x1C, 0x53, 0xBB, 0x6B];
const _cuePoint = [0xBB];
const _cueTime = [0xB3];
const _cueTrackPositions = [0xB7];
const _cueTrack = [0xF7];
const _cueClusterPosition = [0xF1];
