// The Arcade: Jarvix Hop and Jarvix Slice with their best scores. A page
// inside the tabs, so the mini player stays and the music keeps going.
// Opened from the Jarvix bubble's hold menu (phones only).

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:Bloomee/core/models/exported.dart';
import 'package:Bloomee/core/theme/app_theme.dart';
import 'package:Bloomee/screens/screen/jarvix_hop.dart';
import 'package:Bloomee/screens/screen/jarvix_slice.dart';
import 'package:Bloomee/screens/widgets/saathi_blob.dart';
import 'package:Bloomee/services/account/account.dart';
import 'package:Bloomee/services/arcade_scores.dart';
import 'package:Bloomee/services/db/dao/history_dao.dart';
import 'package:Bloomee/services/db/dao/settings_dao.dart';
import 'package:Bloomee/services/db/dao/track_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';
import 'package:Bloomee/utils/load_image.dart';
import 'package:flutter/material.dart';

class ArcadeScreen extends StatefulWidget {
  const ArcadeScreen({super.key});

  /// Shown once on the hold menu's "Arcade" until the page is opened.
  static const seenKey = 'arcade_seen';

  @override
  State<ArcadeScreen> createState() => _ArcadeScreenState();
}

class _ArcadeScreenState extends State<ArcadeScreen> {
  final _settings = SettingsDAO(DBProvider.db);
  int _hop = 0, _slice = 0;
  bool _sound = true;
  List<Track> _covers = const [];

  @override
  void initState() {
    super.initState();
    _settings.putSettingBool(ArcadeScreen.seenKey, true);
    _load();
  }

  Future<void> _load() async {
    final hop = await ArcadeScores.best('hop');
    final slice = await ArcadeScores.best('slice');
    final sound = await _settings.getSettingBool(ArcadeScores.soundKey);
    final history =
        await HistoryDAO(DBProvider.db, TrackDAO(DBProvider.db)).getHistory(limit: 20);
    if (!mounted) return;
    final seen = <String>{};
    setState(() {
      _hop = hop;
      _slice = slice;
      _sound = sound ?? true;
      _covers = [
        for (final t in history)
          if (t.thumbnail.url.isNotEmpty && seen.add(t.id)) t
      ].take(6).toList();
    });
  }

  Future<void> _open(Widget game) async {
    await Navigator.of(context, rootNavigator: true)
        .push(MaterialPageRoute(builder: (_) => game));
    if (mounted) _load(); // fresh best scores
  }

  void _toggleSound() {
    setState(() => _sound = !_sound);
    _settings.putSettingBool(ArcadeScores.soundKey, _sound);
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = Account.instance.signedIn;
    return Scaffold(
      backgroundColor: Default_Theme.themeColor,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 120),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                icon: const Icon(Icons.arrow_back_ios_new_rounded,
                    color: Colors.white70),
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Text('Arcade',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 32,
                      fontWeight: FontWeight.w800)),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 2, 4, 6),
              child: Text(
                  'Games made from your own music. The song keeps playing.',
                  style: TextStyle(color: Colors.white60, fontSize: 13.5)),
            ),
            _GameCard(
              title: 'Jarvix Hop',
              subtitle: 'Fly through your songs · Best $_hop',
              art: _HopArt(_covers),
              onPlay: () => _open(const JarvixHop()),
            ),
            _GameCard(
              title: 'Jarvix Slice',
              subtitle: _slice > 0
                  ? 'Slice your covers, dodge the ads · Best $_slice'
                  : 'Slice your covers, dodge the ads',
              isNew: _slice == 0,
              art: const CustomPaint(painter: _SliceArtPainter()),
              onPlay: () => _open(const JarvixSlice()),
            ),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (signedIn)
                const _Chip(text: '🏆 Best scores saved to your account'),
              _Chip(
                  text: _sound ? '🔊 Game sounds: on' : '🔇 Game sounds: off',
                  onTap: _toggleSound),
            ]),
          ],
        ),
      ),
    );
  }
}

class _GameCard extends StatelessWidget {
  const _GameCard(
      {required this.title,
      required this.subtitle,
      required this.art,
      required this.onPlay,
      this.isNew = false});
  final String title, subtitle;
  final Widget art;
  final VoidCallback onPlay;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: GestureDetector(
        onTap: onPlay,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            height: 222,
            child: Stack(fit: StackFit.expand, children: [
              const ColoredBox(color: Color(0xFF16121A)),
              art,
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: [0.45, 1],
                    colors: [Color(0x00000000), Color(0xCC000000)],
                  ),
                ),
              ),
              if (isNew)
                Positioned(
                  top: 14,
                  left: 16,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        color: const Color(0xFFFF7A29),
                        borderRadius: BorderRadius.circular(8)),
                    child: const Text('NEW',
                        style: TextStyle(
                            color: Color(0xFF131113),
                            fontSize: 11,
                            fontWeight: FontWeight.w800)),
                  ),
                ),
              Positioned(
                left: 18,
                right: 18,
                bottom: 14,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                shadows: [Shadow(blurRadius: 10)])),
                        Text(subtitle,
                            style: const TextStyle(
                                color: Color(0xFFE9E3EF),
                                fontSize: 13,
                                shadows: [Shadow(blurRadius: 8)])),
                      ],
                    ),
                  ),
                  Container(
                    width: 50,
                    height: 50,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFF7A29),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: Color(0x66FF7A29), blurRadius: 18)
                      ],
                    ),
                    child: const Icon(Icons.play_arrow_rounded,
                        color: Color(0xFF131113), size: 30),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, this.onTap});
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Text(text,
              style: const TextStyle(color: Color(0xFFE9E3EF), fontSize: 12)),
        ),
      );
}

/// Pixel sky in two colours, drawn once.
class _SkyPainter extends CustomPainter {
  const _SkyPainter(this.c1, this.c2, this.seed);
  final Color c1, c2;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final p = slicePixelSky(size, c1, c2, seed: seed);
    canvas.drawPicture(p);
    p.dispose();
  }

  @override
  bool shouldRepaint(_SkyPainter old) => false;
}

/// Hop's card: Jarvix between two pillars of the user's own covers.
class _HopArt extends StatelessWidget {
  const _HopArt(this.covers);
  final List<Track> covers;

  @override
  Widget build(BuildContext context) {
    Widget pillar(Iterable<Track> ts) => Column(children: [
          for (final t in ts)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: SizedBox(
                width: 38,
                height: 38,
                child: LoadImageCached(
                    imageUrl: t.thumbnail.urlLow ?? t.thumbnail.url,
                    borderRadius: BorderRadius.circular(4)),
              ),
            ),
        ]);
    return Stack(children: [
      const Positioned.fill(
          child: CustomPaint(
              painter: _SkyPainter(Color(0xFF12B3A2), Color(0xFF86E8DC), 21))),
      Positioned(left: 60, top: -4, child: pillar(covers.take(2))),
      Positioned(left: 60, bottom: 40, child: pillar(covers.skip(2).take(1))),
      Positioned(right: 70, top: -4, child: pillar(covers.skip(3).take(1))),
      Positioned(right: 70, bottom: 0, child: pillar(covers.skip(4).take(2))),
      const Positioned(
        left: 0,
        right: 0,
        top: 74,
        child: Center(
          child: SaathiBlob(
              size: 40,
              colors: (Color(0xFF12B3A2), Color(0xFF86E8DC)),
              state: BlobState.playing),
        ),
      ),
    ]);
  }
}

/// Slice's card: a cut vinyl, a J, a note and an AD under the blade.
class _SliceArtPainter extends CustomPainter {
  const _SliceArtPainter();

  @override
  void paint(Canvas c, Size size) {
    const c1 = Color(0xFFFF4F9A), c2 = Color(0xFFFFA0CC);
    final sky = slicePixelSky(size, c1, c2, seed: 4);
    c.drawPicture(sky);
    sky.dispose();
    final w = size.width, h = size.height;
    for (final (side, dx, dy, rot) in [(0, -10.0, -8.0, 0.9), (1, 14.0, 12.0, 1.15)]) {
      c.save();
      c.translate(w * 0.45 + dx, h * 0.4 + dy);
      c.rotate(rot);
      c.clipRect(Rect.fromLTWH(-60, side == 0 ? -60 : 0, 120, 60));
      drawVinyl(c, 38, null, 'Kesariya');
      c.restore();
    }
    void at(Offset o, double r, void Function() draw) {
      c.save();
      c.translate(o.dx, o.dy);
      c.rotate(r);
      draw();
      c.restore();
    }

    at(Offset(w * 0.8, h * 0.25), 0.3,
        () => drawGlyph(c, 'J', Offset.zero, 5, Paint()..color = const Color(0xFF18C9ED)));
    at(Offset(w * 0.2, h * 0.27), -0.2,
        () => drawGlyph(c, '♪', Offset.zero, 4.5, Paint()..color = const Color(0xFFFFD45A)));
    at(Offset(w * 0.85, h * 0.6), -0.2, () => drawAd(c, 30));
    final blade = Paint()
      ..shader = ui.Gradient.linear(Offset(w * 0.18, h * 0.68),
          Offset(w * 0.8, h * 0.2), [c1, c2])
      ..strokeCap = StrokeCap.round;
    final pts = [
      for (var i = 0; i <= 6; i++)
        Offset(w * (0.18 + i * 0.1), h * (0.68 - i * 0.08 - math.sin(i / 2) * 0.01))
    ];
    for (var i = 1; i < pts.length; i++) {
      c.drawLine(pts[i - 1], pts[i], blade..strokeWidth = 2 + i * 1.6);
    }
  }

  @override
  bool shouldRepaint(_SliceArtPainter old) => false;
}
