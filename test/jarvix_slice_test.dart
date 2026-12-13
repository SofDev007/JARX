import 'dart:math' as math;

import 'package:Bloomee/core/models/exported.dart';
import 'package:Bloomee/screens/screen/jarvix_slice.dart';
import 'package:flutter_test/flutter_test.dart';

Track _t(String id) => Track(
      id: id,
      title: id,
      artists: const [],
      thumbnail: const Artwork(url: 'x', layout: ImageLayout.square),
      isExplicit: false,
    );

SliceWorld _world() => SliceWorld(400, 800, [_t('a'), _t('b')], rng: math.Random(1))
  ..started = true;

/// Puts [p] still at (200, 400) and swipes straight through it.
void _cutOne(SliceWorld w, SlicePiece p) {
  w.pieces
    ..clear()
    ..add(p);
  w.down(const Offset(100, 400));
  w.move(const Offset(300, 400));
  w.up();
}

SlicePiece _piece(SliceKind k, {Track? track, String ch = ''}) =>
    SlicePiece(k, 200, 400, 0, 0, 0, 0, track: track, ch: ch);

void main() {
  test('nothing is thrown before the first touch', () {
    final w = SliceWorld(400, 800, [], rng: math.Random(1));
    w.step(2);
    expect(w.pieces, isEmpty);
    w.down(const Offset(10, 10));
    expect(w.started, isTrue);
    expect(w.pieces, isNotEmpty);
  });

  test('a fast swipe between two frames still cuts (segment test)', () {
    final w = _world();
    _cutOne(w, _piece(SliceKind.note));
    expect(w.pieces, isEmpty);
    expect(w.halves.length, 2);
    expect(w.score, 1);
  });

  test('cutting the song on air scores double', () {
    final w = _world()..nowPlayingId = 'a';
    _cutOne(w, _piece(SliceKind.cover, track: _t('a')));
    expect((w.score, w.coversCut), (2, 1));
    expect(w.events, contains(SliceEvent.nowPlaying));
  });

  test('an AD costs a life and the combo; three end the game', () {
    final w = _world();
    _cutOne(w, _piece(SliceKind.note));
    expect(w.combo, 1);
    _cutOne(w, _piece(SliceKind.ad));
    expect((w.lives, w.combo, w.over), (2, 0, false));
    _cutOne(w, _piece(SliceKind.ad));
    _cutOne(w, _piece(SliceKind.ad));
    expect(w.over, isTrue);
    expect(w.events, contains(SliceEvent.over));
  });

  test('missed pieces cost nothing', () {
    final w = _world();
    w.pieces
      ..clear()
      ..add(SlicePiece(SliceKind.cover, 200, 900, 0, 50, 0, 0, track: _t('b')));
    w.spawnIn = 99;
    w.step(0.5);
    expect(w.pieces, isEmpty);
    expect((w.lives, w.over), (SliceWorld.lives0, false));
  });

  test('J-A-R-X in order gives +20; a wrong letter does not advance', () {
    final w = _world();
    _cutOne(w, _piece(SliceKind.letter, ch: 'A'));
    expect(w.jarx, 0);
    for (final ch in ['J', 'A', 'R', 'X']) {
      _cutOne(w, _piece(SliceKind.letter, ch: ch));
    }
    expect((w.jarx, w.jarxBonus), (0, 1));
    expect(w.events, contains(SliceEvent.jarx));
    // Combo 1..5 = 15 points from the letters, plus the bonus.
    expect(w.score, 15 + 20);
  });

  test('roasts always say something', () {
    final rng = math.Random(3);
    for (var i = 0; i < 20; i++) {
      expect(sliceRoast(i.isEven ? _t('Kesariya') : null, rng), isNotEmpty);
    }
  });
}
