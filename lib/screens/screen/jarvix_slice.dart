// Jarvix Slice: swipe to cut flying vinyls made of the user's own song
// covers, pixel notes and the letters J-A-R-X. Never cut an AD (JARX has
// none): each one costs one of three Jarvix lives. Missed pieces cost
// nothing. The cover of the song that is playing scores double.
// Cut test and the halves that split across the stroke follow Originkit's
// Slice Blade; everything else is JARX's own.
// Opened from the Arcade page.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:Bloomee/blocs/media_player/bloomee_player_cubit.dart';
import 'package:Bloomee/blocs/mini_player/mini_player_cubit.dart';
import 'package:Bloomee/core/models/exported.dart';
import 'package:Bloomee/screens/screen/jarvix_hop.dart';
import 'package:Bloomee/screens/widgets/saathi_blob.dart';
import 'package:Bloomee/services/ai/saathi.dart' show MoodTags;
import 'package:Bloomee/services/arcade_scores.dart';
import 'package:Bloomee/services/db/dao/history_dao.dart';
import 'package:Bloomee/services/db/dao/playlist_dao.dart';
import 'package:Bloomee/services/db/dao/settings_dao.dart';
import 'package:Bloomee/services/db/dao/track_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';
import 'package:Bloomee/services/recommendations/song_card.dart' show Mood;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

void openJarvixSlice(BuildContext context) =>
    Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute(builder: (_) => const JarvixSlice()));

enum SliceKind { cover, note, letter, gold, ad }

enum SliceEvent { cut, nowPlaying, combo, letter, jarx, gold, ad, over }

class SlicePiece {
  SlicePiece(this.kind, this.x, this.y, this.vx, this.vy, this.rot, this.vr,
      {this.track, this.ch = ''});
  final SliceKind kind;
  double x, y, vx, vy, rot, vr;
  final Track? track;
  final String ch;

  double get radius => switch (kind) {
        SliceKind.cover => 44,
        SliceKind.ad => 36,
        SliceKind.gold => 32,
        _ => 26,
      };
}

/// One side of a cut piece; [cutA] is in the piece's own frame so the split
/// turns with it.
class SliceHalf {
  SliceHalf(this.piece, this.x, this.y, this.vx, this.vy, this.rot, this.vr,
      this.cutA, this.side);
  final SlicePiece piece;
  double x, y, vx, vy, rot, vr, life = 1.4;
  final double cutA;
  final int side;
}

/// Text that floats up from a cut and fades.
class SliceFloater {
  SliceFloater(this.text, this.x, this.y, this.color);
  final String text;
  final double x;
  double y, age = 0;
  final Color color;
}

double segDist(Offset a, Offset b, Offset p) {
  final d = b - a;
  final len2 = d.dx * d.dx + d.dy * d.dy;
  final t = len2 > 0
      ? (((p.dx - a.dx) * d.dx + (p.dy - a.dy) * d.dy) / len2).clamp(0.0, 1.0)
      : 0.0;
  return (p - (a + d * t)).distance;
}

/// The game itself, no Flutter widgets.
class SliceWorld {
  SliceWorld(this.w, this.h, this.songs, {math.Random? rng})
      : _rng = rng ?? math.Random() {
    reset();
  }
  final double w, h;
  final List<Track> songs;
  final math.Random _rng;

  static const lives0 = 3, jarxWord = 'JARX';
  static const comboWindow = 0.45, trailLife = 0.22, spawnEvery = 0.95;
  double get gravity => h * 1.15;

  /// The song on air: its cover scores double.
  String? nowPlayingId;

  final pieces = <SlicePiece>[];
  final halves = <SliceHalf>[];
  final floaters = <SliceFloater>[];

  /// Blade points: (where, age, stroke number).
  final trail = <(Offset, double, int)>[];
  final events = <SliceEvent>[];

  int score = 0, combo = 0, bestCombo = 0, lives = lives0;
  int coversCut = 0, jarx = 0, jarxBonus = 0, _stroke = 0, _next = 0;
  double comboT = 0, spawnIn = 0, flash = 0;
  bool started = false, over = false;
  Offset? _last;

  void reset() {
    pieces.clear();
    halves.clear();
    floaters.clear();
    trail.clear();
    events.clear();
    score = combo = bestCombo = coversCut = jarx = jarxBonus = 0;
    lives = lives0;
    comboT = flash = 0;
    spawnIn = spawnEvery;
    started = over = false;
    _last = null;
  }

  /// Waves come sooner as the score climbs.
  double get ramp => math.min(2.2, 1 + 0.012 * score);
  double get adChance => math.min(0.24, 0.10 + score * 0.0015);

  void start() {
    if (started) return;
    started = true;
    _wave();
  }

  /// Finger down: a new stroke (no line back to the last one).
  void down(Offset p) {
    if (over) return;
    start();
    _stroke++;
    _last = p;
    trail.add((p, 0, _stroke));
  }

  /// Finger moved: every piece the segment touches is cut.
  void move(Offset p) {
    if (over) return;
    final a = _last;
    _last = p;
    trail.add((p, 0, _stroke));
    if (a == null || !started) return;
    for (var i = pieces.length - 1; i >= 0; i--) {
      final q = pieces[i];
      if (segDist(a, p, Offset(q.x, q.y)) <= q.radius) {
        _cut(i, math.atan2(p.dy - a.dy, p.dx - a.dx));
        if (over) return;
      }
    }
  }

  void up() => _last = null;

  void step(double dt) {
    for (final t in trail.indexed) {
      trail[t.$1] = (t.$2.$1, t.$2.$2 + dt, t.$2.$3);
    }
    trail.removeWhere((t) => t.$2 > trailLife);
    for (final f in floaters) {
      f.age += dt;
      f.y -= 60 * dt;
    }
    floaters.removeWhere((f) => f.age > 1.1);
    flash = math.max(0, flash - dt * 3);
    final g = gravity;
    for (final q in halves) {
      q.vy += g * dt;
      q.x += q.vx * dt;
      q.y += q.vy * dt;
      q.rot += q.vr * dt;
      q.life -= dt;
    }
    halves.removeWhere((q) => q.life <= 0 || q.y - 60 > h);
    if (!started || over) return;

    if (comboT > 0) {
      comboT -= dt;
      if (comboT <= 0) combo = 0;
    }
    for (final p in pieces) {
      p.vy += g * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.rot += p.vr * dt;
    }
    // Missed pieces fall away for free.
    pieces.removeWhere((p) => p.vy > 0 && p.y - p.radius > h + 40);
    spawnIn -= dt * ramp;
    if (spawnIn <= 0) {
      spawnIn = spawnEvery;
      _wave();
    }
  }

  void _wave() {
    final n = 2 + _rng.nextInt(3);
    for (var i = 0; i < n; i++) {
      _throw(0.5 + _rng.nextDouble() * 0.24);
    }
  }

  void _throw(double apex) {
    final r = _rng.nextDouble();
    final kind = r < adChance
        ? SliceKind.ad
        : score >= 20 && r < adChance + 0.015
            ? SliceKind.gold
            : r < adChance + 0.15
                ? SliceKind.letter
                : r < adChance + 0.37 || songs.isEmpty
                    ? SliceKind.note
                    : SliceKind.cover;
    Track? track;
    if (kind == SliceKind.cover) {
      // The song on air comes round often, so the ×2 can be found.
      final np = songs.where((t) => t.id == nowPlayingId).firstOrNull;
      track = np != null && _rng.nextDouble() < 0.22
          ? np
          : songs[_next++ % songs.length];
    }
    // Mostly the letter still missing, so J-A-R-X can be finished.
    final ch = kind == SliceKind.letter
        ? (_rng.nextDouble() < 0.6
            ? jarxWord[jarx]
            : jarxWord[_rng.nextInt(jarxWord.length)])
        : '';
    final x = w * (0.14 + _rng.nextDouble() * 0.72);
    final piece = SlicePiece(
      kind,
      x,
      h + 50,
      (w / 2 - x) * 0.28 + (_rng.nextDouble() - 0.5) * 60,
      -math.sqrt(2 * gravity * h * apex),
      _rng.nextDouble() * math.pi * 2,
      (_rng.nextDouble() - 0.5) * 3.4,
      track: track,
      ch: ch,
    );
    pieces.add(piece);
  }

  void _cut(int i, double ang) {
    final p = pieces.removeAt(i);
    final n = Offset(math.cos(ang + math.pi / 2), math.sin(ang + math.pi / 2));
    final kick = 150 + _rng.nextDouble() * 90;
    for (final side in [0, 1]) {
      final sign = side == 0 ? -1 : 1;
      halves.add(SliceHalf(p, p.x, p.y, p.vx + n.dx * kick * sign,
          p.vy + n.dy * kick * sign, p.rot, p.vr + sign * 2.2, ang - p.rot, side));
    }
    if (p.kind == SliceKind.ad) {
      lives--;
      combo = 0;
      comboT = 0;
      flash = 1;
      events.add(SliceEvent.ad);
      floaters.add(SliceFloater('AD!', p.x, p.y, const Color(0xFFFF2D55)));
      if (lives <= 0) {
        over = true;
        events.add(SliceEvent.over);
      }
      return;
    }
    comboT = comboWindow;
    combo++;
    bestCombo = math.max(bestCombo, combo);
    if (combo >= 3) events.add(SliceEvent.combo);
    switch (p.kind) {
      case SliceKind.cover:
        coversCut++;
        final np = p.track != null && p.track!.id == nowPlayingId;
        score += combo * (np ? 2 : 1);
        floaters.add(SliceFloater(
            '${p.track?.title ?? ''}${np ? '  ×2' : ''}',
            p.x,
            p.y - 50,
            Colors.white));
        events.add(np ? SliceEvent.nowPlaying : SliceEvent.cut);
      case SliceKind.note:
        score += combo;
        events.add(SliceEvent.cut);
      case SliceKind.letter:
        score += combo;
        if (p.ch == jarxWord[jarx]) {
          jarx++;
          if (jarx == jarxWord.length) {
            jarx = 0;
            jarxBonus++;
            score += 20;
            floaters.add(SliceFloater(
                'J-A-R-X!  +20', p.x, p.y - 40, const Color(0xFF18C9ED)));
            events.add(SliceEvent.jarx);
          } else {
            events.add(SliceEvent.letter);
          }
        } else {
          events.add(SliceEvent.cut);
        }
      case SliceKind.gold:
        score += 25;
        floaters.add(SliceFloater(
            'Golden AJ  +25', p.x, p.y - 40, const Color(0xFFFFD45A)));
        events.add(SliceEvent.gold);
      case SliceKind.ad:
        break;
    }
  }
}

// ---------------------------------------------------------------- drawing

/// 5x7 pixel letters for the HUD and the flying letters.
const _glyphs = <String, List<String>>{
  '0': ['01110', '10001', '10011', '10101', '11001', '10001', '01110'],
  '1': ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
  '2': ['01110', '10001', '00001', '00010', '00100', '01000', '11111'],
  '3': ['11111', '00010', '00100', '00010', '00001', '10001', '01110'],
  '4': ['00010', '00110', '01010', '10010', '11111', '00010', '00010'],
  '5': ['11111', '10000', '11110', '00001', '00001', '10001', '01110'],
  '6': ['00110', '01000', '10000', '11110', '10001', '10001', '01110'],
  '7': ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
  '8': ['01110', '10001', '10001', '01110', '10001', '10001', '01110'],
  '9': ['01110', '10001', '10001', '01111', '00001', '00010', '01100'],
  'A': ['01110', '10001', '10001', '11111', '10001', '10001', '10001'],
  'B': ['11110', '10001', '10001', '11110', '10001', '10001', '11110'],
  'C': ['01110', '10001', '10000', '10000', '10000', '10001', '01110'],
  'D': ['11100', '10010', '10001', '10001', '10001', '10010', '11100'],
  'E': ['11111', '10000', '10000', '11110', '10000', '10000', '11111'],
  'G': ['01110', '10001', '10000', '10111', '10001', '10001', '01111'],
  'J': ['00111', '00010', '00010', '00010', '00010', '10010', '01100'],
  'M': ['10001', '11011', '10101', '10101', '10001', '10001', '10001'],
  'O': ['01110', '10001', '10001', '10001', '10001', '10001', '01110'],
  'R': ['11110', '10001', '10001', '11110', '10100', '10010', '10001'],
  'S': ['01111', '10000', '10000', '01110', '00001', '00001', '11110'],
  'T': ['11111', '00100', '00100', '00100', '00100', '00100', '00100'],
  'V': ['10001', '10001', '10001', '10001', '10001', '01010', '00100'],
  'X': ['10001', '10001', '01010', '00100', '01010', '10001', '10001'],
  '♪': ['00110', '00111', '00101', '00100', '01100', '11100', '11000'],
};

void drawGlyph(Canvas c, String ch, Offset centre, double px, Paint paint) {
  final rows = _glyphs[ch];
  if (rows == null) return;
  final x0 = centre.dx - 2.5 * px, y0 = centre.dy - 3.5 * px;
  for (var r = 0; r < 7; r++) {
    for (var k = 0; k < 5; k++) {
      if (rows[r][k] == '1') {
        c.drawRect(
            Rect.fromLTWH(x0 + k * px, y0 + r * px, px + 0.4, px + 0.4), paint);
      }
    }
  }
}

/// Pixel text from [left, top]; [centre] centres it on [left] instead.
void drawPixelText(Canvas c, String s, double left, double top, double px,
    Paint paint, {bool centre = false}) {
  final width = s.length * 6 * px - px;
  var x = centre ? left - width / 2 : left;
  for (final ch in s.split('')) {
    if (ch != ' ') drawGlyph(c, ch, Offset(x + 2.5 * px, top + 3.5 * px), px, paint);
    x += 6 * px;
  }
}

/// Pixel night sky in the mood's colours: stars, a moon, two hills.
ui.Picture slicePixelSky(Size size, Color c1, Color c2, {int seed = 11}) {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  const bg = Color(0xFF0B0710), p = 8.0;
  final w = size.width, h = size.height;
  final rng = math.Random(seed);
  c.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [
          Color.lerp(bg, c1, 0.08)!,
          Color.lerp(bg, c2, 0.28)!,
        ]));
  for (var i = 0; i < 90; i++) {
    final s = rng.nextDouble() < 0.15 ? p : p / 2;
    c.drawRect(
        Rect.fromLTWH((rng.nextDouble() * w / p).floor() * p,
            (rng.nextDouble() * h * 0.6 / p).floor() * p, s, s),
        Paint()..color = Colors.white.withValues(alpha: 0.25 + rng.nextDouble() * 0.6));
  }
  final moon = Paint()..color = Color.lerp(Colors.white, c2, 0.25)!;
  final mx = w * 0.74, my = h * 0.2, mr = w * 0.045;
  for (var y = -mr; y < mr; y += p) {
    for (var x = -mr; x < mr; x += p) {
      if (x * x + y * y < mr * mr) {
        c.drawRect(
            Rect.fromLTWH(((mx + x) / p).floor() * p, ((my + y) / p).floor() * p, p, p),
            moon);
      }
    }
  }
  for (final (col, base, amp, f) in [
    (Color.lerp(bg, c2, 0.16)!, 0.70, 0.09, 1.7),
    (Color.lerp(bg, c2, 0.08)!, 0.80, 0.06, 3.1),
  ]) {
    final paint = Paint()..color = col;
    for (var x = 0.0; x < w; x += p) {
      final top = h *
          (base -
              amp *
                  (math.sin(x / w * math.pi * f + f) * 0.6 +
                      math.sin(x / w * 20 + f * 2) * 0.25));
      final y = (top / p).floor() * p;
      c.drawRect(Rect.fromLTWH(x, y, p, h - y), paint);
    }
  }
  return rec.endRecording();
}

/// A record whose label is the song's cover (or a colour from its id).
void drawVinyl(Canvas c, double r, ui.Image? cover, String id,
    {Color? ring}) {
  if (ring != null) {
    c.drawCircle(
        Offset.zero,
        r + 4,
        Paint()
          ..color = ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
  }
  c.drawCircle(Offset.zero, r, Paint()..color = const Color(0xFF0E0D10));
  final groove = Paint()
    ..color = Colors.white.withValues(alpha: 0.08)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2;
  for (var k = 0.55; k < 0.98; k += 0.07) {
    c.drawCircle(Offset.zero, r * k, groove);
  }
  c.drawArc(
      Rect.fromCircle(center: Offset.zero, radius: r * 0.9),
      -0.9,
      0.6,
      false,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5);
  final label = Rect.fromCircle(center: Offset.zero, radius: r * 0.46);
  c.save();
  c.clipPath(Path()..addOval(label));
  if (cover != null) {
    c.drawImageRect(
        cover,
        Rect.fromLTWH(0, 0, cover.width.toDouble(), cover.height.toDouble()),
        label,
        Paint()..filterQuality = FilterQuality.low);
  } else {
    final hue = (id.hashCode % 360).abs().toDouble();
    c.drawRect(
        label,
        Paint()
          ..shader = ui.Gradient.linear(label.topLeft, label.bottomRight, [
            HSVColor.fromAHSV(1, hue, 0.7, 0.95).toColor(),
            HSVColor.fromAHSV(1, (hue + 50) % 360, 0.8, 0.5).toColor(),
          ]));
  }
  c.restore();
  c.drawCircle(Offset.zero, r * 0.06, Paint()..color = const Color(0xFF0E0D10));
}

void drawAd(Canvas c, double s) {
  const red = Color(0xFFFF2D55);
  final w = s * 1.5, h = s * 1.05;
  final box = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: w, height: h),
      const Radius.circular(10));
  c.drawRRect(
      box,
      Paint()
        ..color = red.withValues(alpha: 0.7)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
  c.drawRRect(box, Paint()..color = red);
  drawPixelText(c, 'AD', 0, -3.5 * s * 0.085, s * 0.085,
      Paint()..color = Colors.white,
      centre: true);
  final dot = Offset(w / 2 - 9, -h / 2 + 9);
  c.drawCircle(dot, 6, Paint()..color = Colors.white.withValues(alpha: 0.85));
  drawGlyph(c, 'X', dot, 1.3, Paint()..color = red);
}

void _glow(Canvas c, void Function(Paint) draw, Color col) {
  draw(Paint()
    ..color = col.withValues(alpha: 0.7)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
  draw(Paint()..color = col);
}

void drawPiece(Canvas c, SlicePiece p, ui.Image? cover, bool onAir, Color moodC) {
  switch (p.kind) {
    case SliceKind.cover:
      drawVinyl(c, p.radius, cover, p.track?.id ?? '', ring: onAir ? moodC : null);
    case SliceKind.ad:
      drawAd(c, p.radius * 1.3);
    case SliceKind.note:
      _glow(c, (pt) => drawGlyph(c, '♪', Offset.zero, 6, pt), const Color(0xFFFFD45A));
    case SliceKind.letter:
      _glow(c, (pt) => drawGlyph(c, p.ch, Offset.zero, 7, pt), const Color(0xFF18C9ED));
    case SliceKind.gold:
      _glow(
          c,
          (pt) => drawPixelText(c, 'AJ', 0, -3.5 * 6, 6, pt, centre: true),
          const Color(0xFFFFD45A));
  }
}

class SlicePainter extends CustomPainter {
  SlicePainter(this.world, this.covers, this.sky, this.c1, this.c2, this.best,
      this.hudTop, this.tick);
  final SliceWorld world;
  final Map<String, ui.Image> covers;
  final ui.Picture? sky;
  final Color c1, c2;
  final int best;
  final double hudTop;
  final int tick;

  @override
  void paint(Canvas c, Size size) {
    final w = world;
    if (sky != null) c.drawPicture(sky!);
    // Halves, fading out.
    for (final q in w.halves) {
      c.saveLayer(null, Paint()..color = Colors.white.withValues(alpha: (q.life / 0.6).clamp(0.0, 1.0)));
      c.translate(q.x, q.y);
      c.rotate(q.rot);
      // Clip while turned to the cut, then turn back: the clip keeps the angle.
      final r = q.piece.radius * 1.6;
      c.rotate(q.cutA);
      c.clipRect(Rect.fromLTWH(-r, q.side == 0 ? -r : 0, 2 * r, r));
      c.rotate(-q.cutA);
      drawPiece(c, q.piece, covers[q.piece.track?.id], false, c1);
      c.restore();
    }
    for (final p in w.pieces) {
      c.save();
      c.translate(p.x, p.y);
      c.rotate(p.rot);
      drawPiece(c, p, covers[p.track?.id],
          p.track != null && p.track!.id == w.nowPlayingId, c1);
      c.restore();
    }
    // Blade: a tapering stroke in the mood's colours.
    for (var i = 1; i < w.trail.length; i++) {
      final a = w.trail[i - 1], b = w.trail[i];
      if (a.$3 != b.$3) continue;
      final k = (1 - b.$2 / SliceWorld.trailLife).clamp(0.0, 1.0);
      final paint = Paint()
        ..shader = ui.Gradient.linear(a.$1, b.$1, [c1, c2])
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2 + 12 * k
        ..color = Colors.white.withValues(alpha: 0.25 + 0.75 * k);
      c.drawLine(a.$1, b.$1, paint);
    }
    for (final f in w.floaters) {
      final tp = TextPainter(
        text: TextSpan(
            text: f.text,
            style: TextStyle(
                color: f.color.withValues(alpha: (1 - f.age / 1.1).clamp(0.0, 1.0)),
                fontSize: 18,
                fontWeight: FontWeight.w800,
                shadows: const [Shadow(blurRadius: 8)])),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: size.width * 0.7);
      tp.paint(c, Offset((f.x - tp.width / 2).clamp(8, size.width - tp.width - 8), f.y));
    }
    if (w.combo >= 3 && !w.over) {
      drawPixelText(c, 'X${w.combo} COMBO', size.width / 2, size.height * 0.34, 4,
          Paint()..color = const Color(0xFFFFD45A),
          centre: true);
    }
    // HUD: score, best, the J-A-R-X bar.
    drawPixelText(c, '${w.score}', 18, hudTop, 5, Paint()..color = Colors.white);
    drawPixelText(c, 'BEST ${math.max(best, w.score)}', 19, hudTop + 44, 2,
        Paint()..color = Colors.white54);
    const step = 44.0;
    final x0 = size.width / 2 - step * 1.5;
    for (var i = 0; i < 4; i++) {
      final got = i < w.jarx;
      final centre = Offset(x0 + i * step, hudTop + 88);
      final box = RRect.fromRectAndRadius(
          Rect.fromCenter(center: centre, width: 36, height: 40),
          const Radius.circular(9));
      c.drawRRect(box, Paint()..color = got ? const Color(0x2218C9ED) : const Color(0x0DFFFFFF));
      c.drawRRect(
          box,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = got ? const Color(0xFF18C9ED) : Colors.white30);
      drawGlyph(c, SliceWorld.jarxWord[i], centre, 3.4,
          Paint()..color = got ? const Color(0xFF18C9ED) : Colors.white38);
    }
    if (w.flash > 0) {
      c.drawRect(Offset.zero & size,
          Paint()..color = const Color(0xFFFF2D55).withValues(alpha: w.flash * 0.3));
    }
  }

  @override
  bool shouldRepaint(SlicePainter old) => true;
}

// ------------------------------------------------------------------ sounds

final sliceSounds = <String, (List<double> Function(), double)>{
  'cut': (() => arcadeTone(60, 1400, 600, decay: 6, noise: true), 16),
  'note': (() => [...arcadeTone(70, 1320, 1320), ...arcadeTone(110, 1760, 1760)], 26),
  'jarx': (
    () => [
          ...arcadeTone(70, 1046, 1046),
          ...arcadeTone(70, 1318, 1318),
          ...arcadeTone(70, 1568, 1568),
          ...arcadeTone(160, 2093, 2093),
        ],
    30
  ),
  'ad': (() => arcadeTone(320, 200, 60, decay: 4, noise: true), 36),
};

/// Jarvix's game-over lines; {song} is the last cover cut.
const _roasts = [
  'You sliced an ad. In an ad-free app. Bold.',
  'That was an ad. JARX has none. How did you even find one?',
  'Jarvix worked hard to remove those ads. And you sliced them.',
  'Three ads. Your blade has expensive taste.',
  'Ads 3, you 0. The ads did not even try.',
];
const _songRoasts = [
  '"{song}" was right there. You chose the ad.',
  'You cut "{song}" so well. Then you met an ad.',
];

String sliceRoast(Track? last, math.Random rng) {
  if (last != null && rng.nextInt(3) == 0) {
    return _songRoasts[rng.nextInt(_songRoasts.length)]
        .replaceAll('{song}', last.title);
  }
  return _roasts[rng.nextInt(_roasts.length)];
}

const _cheers = ['Clean cut! 🔥', 'Smooth.', 'Ooh, sharp!', 'That one slapped.'];

// ------------------------------------------------------------------ screen

class JarvixSlice extends StatefulWidget {
  const JarvixSlice({super.key});

  @override
  State<JarvixSlice> createState() => _JarvixSliceState();
}

class _JarvixSliceState extends State<JarvixSlice>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _settings = SettingsDAO(DBProvider.db);
  final _sfx = ArcadeSfx(sliceSounds, 'jarvix_slice');
  final _rng = math.Random();
  final _songs = <Track>[];
  final _covers = <String, ui.Image>{};
  SliceWorld? _world;
  ui.Picture? _sky;
  (Size, Color)? _skyFor;
  Duration _last = Duration.zero, _now = Duration.zero;
  Duration _overAt = Duration.zero, _sayAt = const Duration(days: -1);
  int _best = 0, _tick0 = 0;
  bool _newBest = false, _gone = false;
  String _say = '', _roast = '';
  Track? _lastCut;

  @override
  void initState() {
    super.initState();
    _load();
    _sfx.load();
    _ticker.start();
  }

  Future<void> _load() async {
    final trackDao = TrackDAO(DBProvider.db);
    final lists = await Future.wait([
      HistoryDAO(DBProvider.db, trackDao).getHistory(limit: 80),
      PlaylistDAO(DBProvider.db, trackDao)
          .loadPlaylist(PlaylistDAO.likedPlaylist)
          .then((p) => p.tracks),
    ]);
    final best = await ArcadeScores.best('slice');
    final sound = await _settings.getSettingBool(ArcadeScores.soundKey);
    if (!mounted) return;
    final seen = <String>{};
    final np = context.read<MiniPlayerCubit>().state.track;
    setState(() {
      _songs.addAll([
        for (final t in [if (np != null) np, ...lists.expand((l) => l)])
          if (t.thumbnail.url.isNotEmpty && seen.add(t.id)) t
      ]..shuffle());
      _best = best;
      _sfx.on = sound ?? true;
    });
    // Covers load in the background; until then a coloured label.
    for (final t in _songs.take(30)) {
      if (_gone) return;
      final url = t.thumbnail.urlLow ?? t.thumbnail.url;
      if (url.isEmpty) continue;
      final img = await _image(url);
      if (img == null) continue;
      if (_gone) {
        img.dispose();
        return;
      }
      _covers[t.id] = img;
    }
  }

  Future<ui.Image?> _image(String url) {
    final done = Completer<ui.Image?>();
    final stream =
        CachedNetworkImageProvider(url).resolve(ImageConfiguration.empty);
    late final ImageStreamListener l;
    l = ImageStreamListener((info, _) {
      if (!done.isCompleted) done.complete(info.image.clone());
      info.dispose();
      stream.removeListener(l);
    }, onError: (_, __) {
      if (!done.isCompleted) done.complete(null);
      stream.removeListener(l);
    });
    stream.addListener(l);
    return done.future.timeout(const Duration(seconds: 8), onTimeout: () {
      stream.removeListener(l);
      return null;
    });
  }

  void _show(String text) {
    _say = text;
    _sayAt = _now;
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _last).inMicroseconds / 1e6).clamp(0.0, 1 / 30);
    _last = _now = elapsed;
    final w = _world;
    if (w == null) return;
    w.nowPlayingId = context.read<MiniPlayerCubit>().state.track?.id;
    w.step(dt);
    for (final e in w.events) {
      switch (e) {
        case SliceEvent.cut:
          _sfx.play('cut');
          HapticFeedback.selectionClick();
          if (_rng.nextInt(5) == 0) _show(_cheers[_rng.nextInt(_cheers.length)]);
        case SliceEvent.nowPlaying:
          _sfx.play('note');
          HapticFeedback.lightImpact();
          _show('Double for the song on air!');
        case SliceEvent.combo:
          if (w.combo == 3 || w.combo % 5 == 0) _show('Combo ×${w.combo}!');
        case SliceEvent.letter:
          _sfx.play('note');
        case SliceEvent.jarx:
          _sfx.play('jarx');
          HapticFeedback.mediumImpact();
          _show("J-A-R-X! That's my name!");
        case SliceEvent.gold:
          _sfx.play('jarx');
          HapticFeedback.mediumImpact();
          _show('Golden AJ! The boss approves.');
        case SliceEvent.ad:
          _sfx.play('ad');
          HapticFeedback.heavyImpact();
          _show(w.lives > 0 ? 'Ouch, an ad!' : '');
        case SliceEvent.over:
          _overAt = elapsed;
          _roast = sliceRoast(_lastCut, _rng);
          _newBest = w.score > _best;
          if (_newBest) {
            _best = w.score;
            ArcadeScores.offer('slice', _best);
          }
      }
    }
    // Remember the last cover cut, for the roast.
    for (final q in w.halves.reversed) {
      if (q.piece.kind == SliceKind.cover && q.piece.track != null) {
        _lastCut = q.piece.track;
        break;
      }
    }
    w.events.clear();
    _tick0++;
    setState(() {});
  }

  void _toggleSound() {
    setState(() => _sfx.on = !_sfx.on);
    _settings.putSettingBool(ArcadeScores.soundKey, _sfx.on);
  }

  @override
  void dispose() {
    _gone = true;
    _ticker.dispose();
    _sfx.dispose();
    for (final i in _covers.values) {
      i.dispose();
    }
    _sky?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: const Color(0xFF0B0710),
      body: ValueListenableBuilder<Mood?>(
        valueListenable: MoodTags.nowMood,
        builder: (context, mood, _) {
          final (c1, c2) = moodColors(mood);
          return LayoutBuilder(builder: (context, box) {
            final size = box.biggest;
            var w = _world;
            if (w == null || w.w != size.width || w.h != size.height) {
              w = _world = SliceWorld(size.width, size.height, _songs);
            }
            if (_skyFor != (size, c2)) {
              _sky?.dispose();
              _sky = slicePixelSky(size, c1, c2);
              _skyFor = (size, c2);
            }
            final world = w;
            final sayOpacity =
                (1 - (_now - _sayAt).inMilliseconds / 1300).clamp(0.0, 1.0);
            return Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => world.down(e.localPosition),
              onPointerMove: (e) => world.move(e.localPosition),
              onPointerUp: (_) => world.up(),
              onPointerCancel: (_) => world.up(),
              // Scaffold bodies are loosely sized: without expand the Stack
              // shrank to its top bar (black screen, strip under the notch).
              child: Stack(fit: StackFit.expand, children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: SlicePainter(world, _covers, _sky, c1, c2,
                          _best, top + 56, _tick0),
                    ),
                  ),
                ),
                // Lives: three little Jarvixes.
                Positioned(
                  top: top + 54,
                  right: 14,
                  child: Row(children: [
                    for (var i = 0; i < SliceWorld.lives0; i++)
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Opacity(
                          opacity: i < world.lives ? 1 : 0.25,
                          child: SaathiBlob(
                            size: 28,
                            colors: (c1, c2),
                            state: i < world.lives
                                ? BlobState.playing
                                : BlobState.offline,
                          ),
                        ),
                      ),
                  ]),
                ),
                Positioned(
                  top: top,
                  left: 0,
                  right: 0,
                  child: Row(children: [
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white70),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: Icon(
                          _sfx.on
                              ? Icons.volume_up_rounded
                              : Icons.volume_off_rounded,
                          color: Colors.white70),
                      onPressed: _toggleSound,
                    ),
                  ]),
                ),
                // Jarvix reacts, bottom right.
                Positioned(
                  right: 16,
                  bottom: MediaQuery.paddingOf(context).bottom + 92,
                  child: IgnorePointer(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Opacity(
                        opacity: sayOpacity,
                        child: _say.isEmpty
                            ? const SizedBox()
                            : Container(
                                margin: const EdgeInsets.only(bottom: 30, right: 4),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 8),
                                decoration: const BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.only(
                                    topLeft: Radius.circular(14),
                                    topRight: Radius.circular(14),
                                    bottomLeft: Radius.circular(14),
                                    bottomRight: Radius.circular(4),
                                  ),
                                ),
                                child: Text(_say,
                                    style: const TextStyle(
                                        color: Color(0xFF151219),
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14)),
                              ),
                      ),
                      SaathiBlob(
                        size: 50,
                        colors: (c1, c2),
                        state: world.over ? BlobState.offline : BlobState.playing,
                      ),
                    ]),
                  ),
                ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: MediaQuery.paddingOf(context).bottom + 14,
                  child: const _NowPlayingStrip(),
                ),
                if (!world.started) _ready(),
                if (world.over) _gameOver(world),
              ]),
            );
          });
        },
      ),
    );
  }

  Widget _ready() => IgnorePointer(
        child: Align(
          alignment: const Alignment(0, 0.15),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Jarvix Slice',
                style: TextStyle(
                    fontSize: 34, fontWeight: FontWeight.w800, color: Colors.white)),
            const SizedBox(height: 6),
            const Text('Swipe to slice your songs. Never cut an AD.',
                style: TextStyle(color: Colors.white70, fontSize: 16)),
            const SizedBox(height: 4),
            const Text('Song on air ×2  ·  spell J-A-R-X for +20',
                style: TextStyle(color: Colors.white54, fontSize: 13)),
            if (_best > 0) ...[
              const SizedBox(height: 6),
              Text('Best: $_best', style: const TextStyle(color: Colors.white54)),
            ],
            const SizedBox(height: 14),
            const Text('Touch to start',
                style: TextStyle(
                    color: Color(0xFFFFD45A), fontWeight: FontWeight.w700)),
          ]),
        ),
      );

  Widget _gameOver(SliceWorld w) {
    final ready = _now - _overAt > const Duration(milliseconds: 600);
    Widget stat(String n, String label) => Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              Text(n,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
              Text(label,
                  style: const TextStyle(color: Colors.white60, fontSize: 11.5)),
            ]),
          ),
        );
    return Positioned.fill(
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.6),
        child: Center(
          child: Container(
            margin: const EdgeInsets.all(22),
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
            decoration: BoxDecoration(
              color: const Color(0xEE141017),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            ),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(
                height: 44,
                width: double.infinity,
                child: CustomPaint(painter: _PixelTitle('GAME OVER')),
              ),
              const SizedBox(height: 10),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                _big('${w.score}', 'score'),
                const SizedBox(width: 26),
                _big('$_best', 'best'),
              ]),
              if (_newBest)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('NEW BEST!',
                      style: TextStyle(
                          color: Color(0xFFFFD45A),
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1)),
                ),
              const SizedBox(height: 14),
              Row(children: [
                stat('${w.coversCut}', 'covers cut'),
                stat('x${w.bestCombo}', 'best combo'),
                stat('${w.jarxBonus}', 'JARX bonus'),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                const SaathiBlob(
                    size: 46,
                    colors: (Color(0xFFFF6A00), Color(0xFFFFB36B)),
                    state: BlobState.playing),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(11),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.only(
                        topLeft: Radius.circular(14),
                        topRight: Radius.circular(14),
                        bottomRight: Radius.circular(14),
                        bottomLeft: Radius.circular(4),
                      ),
                    ),
                    child: Text(_roast,
                        style: const TextStyle(
                            color: Color(0xFF151219),
                            fontWeight: FontWeight.w600,
                            fontSize: 14)),
                  ),
                ),
              ]),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.08),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16))),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Arcade',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(
                        backgroundColor: const Color(0xFFFF7A29),
                        foregroundColor: const Color(0xFF131113),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16))),
                    onPressed: ready
                        ? () => setState(() {
                              w.reset();
                              _say = '';
                              _newBest = false;
                              _lastCut = null;
                            })
                        : null,
                    child: const Text('Play again',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _big(String n, String label) => Column(children: [
        Text(n,
            style: const TextStyle(
                color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800)),
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
      ]);
}

class _PixelTitle extends CustomPainter {
  _PixelTitle(this.text);
  final String text;

  @override
  void paint(Canvas c, Size size) {
    final px = math.min(5.0, size.width / (text.length * 6));
    final top = (size.height - 7 * px) / 2;
    drawPixelText(c, text, size.width / 2, top, px,
        Paint()
          ..color = const Color(0xFFFE385E).withValues(alpha: 0.6)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
        centre: true);
    drawPixelText(c, text, size.width / 2, top, px,
        Paint()..color = const Color(0xFFFE385E),
        centre: true);
  }

  @override
  bool shouldRepaint(_PixelTitle old) => old.text != text;
}

/// The song playing now, with play/pause; its cover scores double.
class _NowPlayingStrip extends StatelessWidget {
  const _NowPlayingStrip();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MiniPlayerCubit, MiniPlayerState>(
      builder: (context, state) {
        final t = state.track;
        if (t == null) return const SizedBox();
        final url = t.thumbnail.urlLow ?? t.thumbnail.url;
        final artist = t.artists.map((a) => a.name).take(2).join(', ');
        return Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 40,
                height: 40,
                child: url.isEmpty
                    ? const ColoredBox(color: Colors.white10)
                    : Image(
                        image: CachedNetworkImageProvider(url),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            const ColoredBox(color: Colors.white10)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(artist.isEmpty ? t.title : '${t.title} · $artist',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 14)),
                  const Text('Cut this cover for ×2',
                      style: TextStyle(color: Colors.white60, fontSize: 12)),
                ],
              ),
            ),
            IconButton(
              icon: Icon(
                  state.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: Colors.white),
              onPressed: () {
                final p = context.read<BloomeePlayerCubit>().bloomeePlayer;
                state.isPlaying ? p.pause() : p.play();
              },
            ),
          ]),
        );
      },
    );
  }
}
