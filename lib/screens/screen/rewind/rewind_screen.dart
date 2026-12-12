// JARX Rewind (2.3.4+62): the year in music as full-screen stories.
// Opens with the user's own reverse sound, "Going Back in Time" and a fast
// backwards spiral of their album covers; then slides built from their own
// listening (lib/services/rewind/rewind_data.dart). Tap right = next, tap
// left = back, hold = pause. The year's top songs play behind it.

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:Bloomee/core/models/media_playlist_model.dart';
import 'package:Bloomee/routes/app_router.dart';
import 'package:Bloomee/screens/screen/home_views/timer_view.dart';
import 'package:Bloomee/screens/screen/jarvix_hop.dart';
import 'package:Bloomee/screens/screen/saathi_chat.dart';
import 'package:Bloomee/services/ai/jarvix_actions.dart';
import 'package:Bloomee/screens/screen/rewind/rewind_art.dart';
import 'package:Bloomee/screens/widgets/jam_widgets.dart';
import 'package:Bloomee/screens/widgets/snackbar.dart';
import 'package:Bloomee/services/audio_service_initializer.dart';
import 'package:Bloomee/services/db/dao/history_dao.dart';
import 'package:Bloomee/services/db/dao/playlist_dao.dart';
import 'package:Bloomee/services/db/dao/track_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';
import 'package:Bloomee/services/recommendations/song_card.dart';
import 'package:Bloomee/services/rewind/rewind_data.dart';
import 'package:Bloomee/services/rewind/rewind_flag.dart';
import 'package:Bloomee/services/your_corner.dart';
import 'package:Bloomee/utils/load_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:media_kit/media_kit.dart' as mk;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

Future<void> openRewind(BuildContext context, int year) =>
    Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 350),
      pageBuilder: (_, __, ___) => RewindScreen(year: year),
      transitionsBuilder: (_, a, __, child) =>
          FadeTransition(opacity: a, child: child),
    ));

/// The Home tile "Rewind <year>" (shown while [RewindFlag.year] is set).
class RewindTile extends StatefulWidget {
  const RewindTile({super.key});

  @override
  State<RewindTile> createState() => _RewindTileState();
}

class _RewindTileState extends State<RewindTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(
      vsync: this, duration: const Duration(seconds: 60))
    ..repeat();

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int?>(
        valueListenable: RewindFlag.year,
        builder: (context, year, _) {
          if (year == null) return const SizedBox.shrink();
          // Only once the year has enough listening for a story.
          return FutureBuilder<bool>(
            future: rewindEnough(year),
            builder: (context, ok) => ok.data != true
                ? const SizedBox.shrink()
                : _tile(context, year),
          );
        },
      );

  Widget _tile(BuildContext context, int year) => Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
            child: GestureDetector(
              onTap: () => openRewind(context, year),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: SizedBox(
                  height: 110,
                  child: Stack(fit: StackFit.expand, children: [
                    AnimatedBuilder(
                      animation: _spin,
                      builder: (_, __) => CustomPaint(
                          painter: PolarCheckerPainter(_spin.value * 60,
                              bg: RewindColors.paper, fg: RewindColors.ink)),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [
                          RewindColors.ink,
                          RewindColors.ink.withValues(alpha: .85),
                          RewindColors.ink.withValues(alpha: 0),
                        ], stops: const [0, .55, 1]),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text('Rewind $year',
                              style: display(32, RewindColors.orange)),
                          const SizedBox(height: 4),
                          Text('Your year in music is ready. Tap to go back.',
                              style: body(13, RewindColors.paper)),
                        ],
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          );
}

class RewindScreen extends StatefulWidget {
  const RewindScreen({super.key, required this.year});
  final int year;

  @override
  State<RewindScreen> createState() => _RewindScreenState();
}

class _RewindScreenState extends State<RewindScreen> {
  RewindData? _data;
  Object? _error;
  bool _introDone = false;
  List<String> _covers = [];

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _loadCovers();
    loadRewind(widget.year).then((d) {
      if (mounted) setState(() => _data = d);
    }, onError: (Object e) {
      if (mounted) setState(() => _error = e);
    });
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Future<void> _loadCovers() async {
    try {
      final tracks = await HistoryDAO(DBProvider.db, TrackDAO(DBProvider.db))
          .getHistory(limit: 120);
      final seen = <String>{};
      final covers = [
        for (final t in tracks)
          if (artOf(t) case final a? when seen.add(a)) a
      ];
      if (mounted) setState(() => _covers = covers.take(40).toList());
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    Widget child;
    if (_error != null) {
      child = _Message('Rewind hit a snag.', 'Try again in a bit. ($_error)');
    } else if (!_introDone || data == null) {
      child = _SpiralIntro(
        covers: _covers,
        year: widget.year,
        ready: data != null,
        onDone: () => setState(() => _introDone = true),
      );
    } else if (!data.enough) {
      child = const _Message('Not enough music yet.',
          'Play a few more songs and your Rewind will be ready.');
    } else {
      child = _Stories(data: data);
    }
    return Scaffold(
      backgroundColor: RewindColors.ink,
      body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 500), child: child),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.title, this.text);
  final String title, text;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Stack(children: [
          Positioned.fill(
              child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(title,
                  textAlign: TextAlign.center,
                  style: display(30, RewindColors.paper)),
              const SizedBox(height: 12),
              Text(text,
                  textAlign: TextAlign.center,
                  style: body(15, RewindColors.paper.withValues(alpha: .7))),
            ]),
          )),
          const Positioned(top: 8, right: 8, child: CloseButton(color: RewindColors.paper)),
        ]),
      );
}

// ─── Intro: "Going Back in Time" ─────────────────────────────────────────────

const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December'
];

/// The user's covers on a helix that spins backwards fast while their
/// reverse sound plays and the months tick back from December to January.
/// Ends when the sound is over and the Rewind is worked out.
class _SpiralIntro extends StatefulWidget {
  const _SpiralIntro(
      {required this.covers,
      required this.year,
      required this.ready,
      required this.onDone});
  final List<String> covers;
  final int year;
  final bool ready;
  final VoidCallback onDone;

  @override
  State<_SpiralIntro> createState() => _SpiralIntroState();
}

class _SpiralIntroState extends State<_SpiralIntro>
    with SingleTickerProviderStateMixin {
  static const _soundSeconds = 4.2;
  late final Ticker _ticker;
  double _t = 0;
  double _phase = 0;
  Duration _last = Duration.zero;
  mk.Player? _sound;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
    unawaited(_play());
  }

  Future<void> _play() async {
    try {
      final p = _sound = mk.Player();
      await p.open(mk.Media('asset:///assets/rewind/reverse.mp3'));
    } catch (_) {}
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    _t += dt;
    // Fast backwards, fastest in the middle of the sound; a slow drift
    // while the Rewind is still being worked out.
    final k = (_t / _soundSeconds).clamp(0.0, 1.0);
    final speed = _t < _soundSeconds ? 2 + 26 * math.sin(math.pi * k) : 1.2;
    _phase -= speed * dt;
    if (!_done && _t >= _soundSeconds && widget.ready) {
      _done = true;
      widget.onDone();
    }
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    _sound?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = (_t / _soundSeconds).clamp(0.0, 1.0);
    final month = _months[(11 - (k * 11.99).floor()).clamp(0, 11)];
    final covers = widget.covers;
    return Stack(fit: StackFit.expand, children: [
      CustomPaint(
          painter: RingsPainter(-_t * 3,
              center: const Offset(.5, .5),
              fg: Colors.white.withValues(alpha: .05),
              accent: RewindColors.orange.withValues(alpha: .12))),
      if (covers.isNotEmpty)
        LayoutBuilder(builder: (context, box) => _helix(box, covers)),
      Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(colors: [
            RewindColors.ink.withValues(alpha: .85),
            RewindColors.ink.withValues(alpha: 0),
          ], radius: .55),
        ),
      ),
      Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Going Back in Time',
              textAlign: TextAlign.center,
              style: display(34, RewindColors.paper)
                  .copyWith(letterSpacing: 6 * (1 - k))),
          const SizedBox(height: 14),
          Text(_t < _soundSeconds ? '$month ${widget.year}' : 'Almost there…',
              style: body(16, RewindColors.orange, weight: FontWeight.w700)),
        ]),
      ),
      const Positioned(
          top: 36, right: 8, child: CloseButton(color: RewindColors.paper)),
    ]);
  }

  /// Cards on a helix around a vertical axis: angle and height step per
  /// card; [_phase] moves them along it (negative = backwards in time).
  Widget _helix(BoxConstraints box, List<String> covers) {
    final w = box.maxWidth, h = box.maxHeight;
    final card = w * .34;
    final radius = w * .42;
    const turn = .62; // radians between cards
    final rise = card * .42;
    final cards = <({double z, Widget w})>[];
    const shown = 26;
    for (var i = 0; i < shown; i++) {
      final pos = i + (_phase % 1);
      final idx = (i - _phase.floor()) % covers.length;
      final angle = pos * turn;
      final x = radius * math.sin(angle);
      final z = radius * math.cos(angle);
      final y = (pos - shown / 2) * rise;
      final depth = (z / radius + 1) / 2; // 0 back .. 1 front
      final m = Matrix4.identity()
        ..setEntry(3, 2, .0011)
        ..translateByDouble(x, y, -z, 1)
        ..rotateY(angle);
      cards.add((
        z: z,
        w: Positioned(
          left: w / 2 - card / 2,
          top: h / 2 - card / 2,
          child: Opacity(
            opacity: (.25 + .75 * depth).clamp(0.0, 1.0),
            child: Transform(
              alignment: Alignment.center,
              transform: m,
              child: SizedBox.square(
                dimension: card,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LoadImageCached(imageUrl: covers[idx]),
                ),
              ),
            ),
          ),
        )
      ));
    }
    cards.sort((a, b) => a.z.compareTo(b.z));
    return Stack(children: [for (final c in cards) c.w]);
  }
}

// ─── Stories ────────────────────────────────────────────────────────────────

class _Slide {
  const _Slide(this.seconds, this.bg, this.build,
      {this.share = false, this.waits = false});
  final double seconds;
  final Color bg;
  final Widget Function(double t) build;
  final bool share;

  /// Doesn't move on by itself (the guessing game).
  final bool waits;
}

class _Stories extends StatefulWidget {
  const _Stories({required this.data});
  final RewindData data;

  @override
  State<_Stories> createState() => _StoriesState();
}

class _StoriesState extends State<_Stories>
    with SingleTickerProviderStateMixin {
  late final List<_Slide> _slides = _build(widget.data);
  late final AnimationController _clock =
      AnimationController(vsync: this, duration: _len(0))
        ..addListener(() => setState(() {}))
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed && !_slides[_i].waits) _go(1);
        });
  final _shot = GlobalKey();
  int _i = 0;
  bool _held = false;

  // Guessing game state.
  final _wrong = <int>{};
  bool _guessed = false;
  late final List<RewindSong> _choices =
      (widget.data.topSongs.take(5).toList()..shuffle(math.Random()));

  Duration _len(int i) =>
      Duration(milliseconds: (_slides[i].seconds * 1000).round());

  @override
  void initState() {
    super.initState();
    _clock.forward();
    unawaited(_music());
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  /// The year's top 5 behind the stories, from about the chorus.
  Future<void> _music() async {
    try {
      final player = await PlayerInitializer().getBloomeeMusicPlayer();
      final top = widget.data.topSongs.take(5).map((s) => s.track).toList();
      await player.loadPlaylist(
          Playlist(tracks: top, title: 'Rewind ${widget.data.year}'),
          idx: 0,
          doPlay: true);
      for (var i = 0; i < 20 && mounted; i++) {
        await Future.delayed(const Duration(milliseconds: 500));
        final d = player.mediaItem.valueOrNull?.duration;
        if (d != null && d > const Duration(seconds: 60)) {
          await player.seek(d * .32);
          return;
        }
      }
    } catch (_) {}
  }

  void _go(int by) {
    final next = _i + by;
    if (next < 0) {
      _clock.forward(from: 0);
      return;
    }
    if (next >= _slides.length) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() => _i = next);
    _clock
      ..duration = _len(next)
      ..forward(from: 0);
  }

  void _pick(int i) {
    if (_guessed || _wrong.contains(i)) return;
    HapticFeedback.lightImpact();
    setState(() {
      if (_choices[i].track.id == widget.data.topSongs.first.track.id) {
        _guessed = true;
      } else {
        _wrong.add(i);
        if (_wrong.length >= 2) _guessed = true; // reveal it
      }
    });
    if (_guessed) {
      Future.delayed(const Duration(milliseconds: 1600), () {
        if (mounted && _slides[_i].waits) _go(1);
      });
    }
  }

  Future<void> _share() async {
    _clock.stop();
    try {
      final png = await snapshotPng(_shot);
      if (png == null) return;
      final f = File('${(await getTemporaryDirectory()).path}/jarx_rewind.png');
      await f.writeAsBytes(png);
      await SharePlus.instance.share(ShareParams(
          files: [XFile(f.path)],
          text: 'My JARX Rewind ${widget.data.year} 🎧'));
    } catch (e) {
      SnackbarService.showMessage("Couldn't share it: $e");
    } finally {
      if (mounted && !_held) _clock.forward();
    }
  }

  Future<void> _saveTop50() async {
    final d = widget.data;
    final name = 'Rewind ${d.year} · Top ${d.topSongs.length}';
    try {
      final dao = PlaylistDAO(DBProvider.db, TrackDAO(DBProvider.db));
      final id = await dao.ensurePlaylist(name);
      await dao.addTracksToPlaylist(id, [for (final s in d.topSongs) s.track]);
      SnackbarService.showMessage('Saved "$name" to your library ✅');
    } catch (e) {
      SnackbarService.showMessage("Couldn't save it: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    final slide = _slides[_i];
    final t = _clock.value * slide.seconds;
    final dark = slide.bg.computeLuminance() < .4;
    final fg = dark ? RewindColors.paper : RewindColors.ink;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (e) {
        final w = MediaQuery.sizeOf(context).width;
        _go(e.localPosition.dx < w / 3 ? -1 : 1);
      },
      onLongPressStart: (_) {
        _held = true;
        _clock.stop();
      },
      onLongPressEnd: (_) {
        _held = false;
        _clock.forward();
      },
      child: Stack(fit: StackFit.expand, children: [
        RepaintBoundary(
          key: _shot,
          child: ColoredBox(
            color: slide.bg,
            child: KeyedSubtree(key: ValueKey(_i), child: slide.build(t)),
          ),
        ),
        SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              child: Row(children: [
                for (var i = 0; i < _slides.length; i++)
                  Expanded(
                    child: Container(
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      decoration: BoxDecoration(
                          color: fg.withValues(alpha: .25),
                          borderRadius: BorderRadius.circular(2)),
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor:
                            i < _i ? 1 : (i == _i ? _clock.value : 0),
                        child: Container(
                            decoration: BoxDecoration(
                                color: fg,
                                borderRadius: BorderRadius.circular(2))),
                      ),
                    ),
                  ),
              ]),
            ),
            Row(children: [
              const SizedBox(width: 14),
              Text('JARX Rewind',
                  style: body(13, fg, weight: FontWeight.w800)),
              const Spacer(),
              if (_held)
                Icon(Icons.pause_rounded, color: fg.withValues(alpha: .7)),
              IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icon(Icons.close_rounded, color: fg)),
            ]),
            const Spacer(),
            if (slide.share)
              Padding(
                padding: const EdgeInsets.only(bottom: 22),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: fg,
                      foregroundColor: slide.bg,
                      textStyle: body(14, slide.bg, weight: FontWeight.w800)),
                  onPressed: _share,
                  icon: const Icon(Icons.ios_share_rounded, size: 18),
                  label: const Text('Share this story'),
                ),
              ),
          ]),
        ),
      ]),
    );
  }

  // ─── The slides ───────────────────────────────────────────────────────────

  List<_Slide> _build(RewindData d) {
    final nf = NumberFormat.decimalPattern('en_IN');
    final top = d.topSongs.first;
    final topArtist = d.topArtists.first;
    const ink = RewindColors.ink, paper = RewindColors.paper;
    final s = <_Slide>[];

    // 1. The year.
    s.add(_Slide(5.5, paper, (t) => Stack(fit: StackFit.expand, children: [
          CustomPaint(painter: PolarCheckerPainter(t)),
          Center(
            child: Transform.scale(
              scale: 1.6 - .6 * ease(t, 0, 1.2),
              child: Transform.rotate(
                angle: -.12 * (1 - ease(t, 0, 1.2)),
                child: Container(
                  color: paper,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    fitText('${d.year}', display(120, RewindColors.orange)),
                    Text('Ready to rewind?', style: display(24, ink)),
                  ]),
                ),
              ),
            ),
          ),
        ])));

    // 2. Minutes.
    final silly = sillyComparison(d.minutes, DateTime.now().day);
    final days = d.minutes / 1440;
    s.add(_Slide(8, ink, (t) {
      final count = (d.minutes * ease(t, 2.2, 1.6)).round();
      return Stack(fit: StackFit.expand, children: [
        Align(
            alignment: Alignment.bottomCenter,
            child: pattern(RingsPainter(t, accent: RewindColors.violet),
                height: 300)),
        CustomPaint(painter: ScribblePainter(t, seed: 3)),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 120, 28, 0),
          child: t < 2.2
              ? rise(t, 0, Text('You listened.\nWe counted.',
                  textAlign: TextAlign.center, style: display(36, paper)))
              : Column(children: [
                  fitText(nf.format(count), display(110, RewindColors.violet)),
                  const SizedBox(height: 10),
                  rise(t, 3.6, Text(
                      'minutes of music this year${d.minutesExact ? '' : ' (about)'}.'
                      '${days >= 1 ? ' That\'s ${days.round()} ${days.round() == 1 ? 'whole day' : 'whole days'}.' : ''}',
                      textAlign: TextAlign.center,
                      style: body(17, paper, weight: FontWeight.w700))),
                  if (silly != null) ...[
                    const SizedBox(height: 14),
                    rise(t, 4.6, Text(silly,
                        textAlign: TextAlign.center,
                        style: body(15, paper.withValues(alpha: .75)))),
                  ],
                ]),
        ),
      ]);
    }, share: true));

    // 3. Songs count → the guessing game.
    s.add(_Slide(5, ink, (t) => Stack(fit: StackFit.expand, children: [
          Align(
              alignment: Alignment.bottomCenter,
              child: pattern(StripesPainter(t), height: 260)),
          Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                rise(t, .2, Text('You played ${nf.format(d.songCount)} different songs this year.',
                    textAlign: TextAlign.center, style: display(30, paper, height: 1.1))),
                const SizedBox(height: 14),
                rise(t, 1.4, Text('But can you guess your #1?',
                    style: body(16, RewindColors.orange, weight: FontWeight.w700))),
              ]),
            ),
          ),
        ])));
    s.add(_Slide(30, ink, (t) => _guess(t), waits: true));

    // 4. Top song.
    s.add(_Slide(7, ink, (t) => Stack(fit: StackFit.expand, children: [
          Align(
              alignment: Alignment.topCenter,
              child: pattern(StripesPainter(t, accent: RewindColors.orange), height: 380)),
          Padding(
            padding: const EdgeInsets.fromLTRB(30, 110, 30, 0),
            child: Column(children: [
              Transform.scale(
                scale: .6 + .4 * ease(t, 0, .9),
                child: _cover(top.art, 260),
              ),
              const SizedBox(height: 26),
              rise(t, .8, Text('Your top song', style: display(26, paper))),
              rise(t, 1.1, Text('${top.title}\nby ${top.artist}',
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: body(18, paper, weight: FontWeight.w700))),
              const SizedBox(height: 8),
              rise(t, 1.6, Text('You played it ${top.plays} times.',
                  style: body(15, paper.withValues(alpha: .75)))),
            ]),
          ),
        ]), share: true));

    // 5. Top 5 songs.
    s.add(_Slide(8, ink, (t) => _list(t, 'Your top songs', RewindColors.orange, [
          for (final x in d.topSongs.take(5)) (x.art, x.title, x.artist)
        ]), share: true));

    // 6. On repeat.
    final rep = d.onRepeat;
    if (rep != null) {
      s.add(_Slide(6.5, RewindColors.orange, (t) => Stack(fit: StackFit.expand, children: [
            Align(
                alignment: Alignment.bottomCenter,
                child: pattern(DotsPainter(t, fg: ink, accent: paper), height: 240)),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 130, 28, 0),
              child: Column(children: [
                rise(t, 0, Text('On repeat', style: display(22, ink))),
                const SizedBox(height: 10),
                rise(t, .3, fitText('${rep.plays}×', display(130, ink))),
                rise(t, .9, Text(
                    'On ${DateFormat('d MMMM').format(rep.day)} you played '
                    '"${rep.song.title}" ${rep.plays} times in one day. It must have hit different.',
                    textAlign: TextAlign.center,
                    style: body(17, ink, weight: FontWeight.w700))),
              ]),
            ),
          ]), share: true));
    }

    // 7. Artists teaser: covers cycling in the rings.
    final artists = d.topArtists;
    s.add(_Slide(6.5, ink, (t) {
      final shown = artists.reversed.toList();
      final idx = (t / 1.1).floor().clamp(0, shown.length - 1);
      final a = shown[idx];
      return Stack(fit: StackFit.expand, children: [
        CustomPaint(painter: RingsPainter(t, center: const Offset(.5, .52), gap: 22)),
        Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ClipOval(child: _cover(a.art, 170)),
            const SizedBox(height: 16),
            Container(
                color: ink,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                child: Text(idx == shown.length - 1 ? '…but who is #1?' : a.name,
                    style: body(17, paper, weight: FontWeight.w700))),
          ]),
        ),
        Positioned(
          left: 24,
          right: 24,
          top: 110,
          child: Container(
            color: ink,
            padding: const EdgeInsets.all(8),
            child: Text('You listened to ${nf.format(d.artistCount)} artists. These ${artists.length} were extra special.',
                textAlign: TextAlign.center, style: display(24, paper, height: 1.1)),
          ),
        ),
      ]);
    }));

    // 8. Month by month race.
    if (d.monthTop.length >= 2) {
      s.add(_Slide(2.0 + d.monthTop.length * .9, ink, (t) {
        final k = ((t - .6) / .9).floor().clamp(0, d.monthTop.length - 1);
        final m = d.monthTop[k];
        return Stack(fit: StackFit.expand, children: [
          CustomPaint(painter: ScribblePainter(t, seed: 7, drawIn: 3)),
          Column(children: [
            const SizedBox(height: 110),
            Text('Your #1, month by month', style: display(24, paper)),
            const Spacer(),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
              child: Column(key: ValueKey(k), children: [
                Container(
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: RewindColors.teal, width: 4)),
                  child: ClipOval(child: _cover(m.artist.art, 190)),
                ),
                const SizedBox(height: 18),
                Container(
                  decoration: BoxDecoration(border: Border.all(color: paper, width: 2)),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Text(_months[m.month - 1], style: display(28, paper)),
                ),
                const SizedBox(height: 10),
                Text(m.artist.name, style: body(18, RewindColors.teal, weight: FontWeight.w800)),
              ]),
            ),
            const Spacer(flex: 2),
          ]),
        ]);
      }));
    }

    // 9. Top artist.
    s.add(_Slide(7, ink, (t) => Stack(fit: StackFit.expand, children: [
          CustomPaint(painter: RingsPainter(t, center: const Offset(.5, .33), accent: RewindColors.teal, gap: 30)),
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 140, 28, 0),
            child: Column(children: [
              Transform.scale(
                  scale: .5 + .5 * ease(t, 0, 1),
                  child: ClipOval(child: _cover(topArtist.art, 220))),
              const SizedBox(height: 28),
              Container(
                color: ink,
                padding: const EdgeInsets.all(8),
                child: Column(children: [
                  rise(t, .8, Text('${topArtist.name} is your top artist.',
                      textAlign: TextAlign.center, style: display(28, paper, height: 1.1))),
                  const SizedBox(height: 10),
                  rise(t, 1.4, Text('You spent ${nf.format(topArtist.minutes)} minutes with them.',
                      textAlign: TextAlign.center, style: body(16, paper.withValues(alpha: .8)))),
                ]),
              ),
            ]),
          ),
        ]), share: true));

    // 10. Top 5 artists.
    s.add(_Slide(8, ink, (t) => _list(t, 'Your top artists', RewindColors.teal, [
          for (final a in artists) (a.art, a.name, '${nf.format(a.minutes)} min')
        ], round: true), share: true));

    // 11. Languages.
    if (d.languages.isNotEmpty) {
      s.add(_Slide(7, paper, (t) => Stack(fit: StackFit.expand, children: [
            Align(
                alignment: Alignment.bottomCenter,
                child: pattern(DotsPainter(t), height: 220)),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 120, 28, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                rise(t, 0, Text(
                    d.languages.length == 1
                        ? 'One language. Total loyalty.'
                        : 'Your music spoke ${d.languages.length} languages.',
                    style: display(30, ink, height: 1.1))),
                const SizedBox(height: 28),
                for (final (i, l) in d.languages.take(4).indexed) ...[
                  rise(t, .6 + i * .3, Text(_langName(l.language), style: body(16, ink, weight: FontWeight.w800))),
                  const SizedBox(height: 6),
                  LayoutBuilder(builder: (c, box) => Container(
                        height: 26,
                        width: box.maxWidth * l.percent / 100 * ease(t, .7 + i * .3, 1),
                        color: [RewindColors.orange, RewindColors.teal, RewindColors.violet, RewindColors.pink][i],
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 6),
                        child: Text('${l.percent}%', style: body(13, ink, weight: FontWeight.w800)),
                      )),
                  const SizedBox(height: 14),
                ],
              ]),
            ),
          ]), share: true));
    }

    // 12. Moods.
    if (d.moods.isNotEmpty) {
      s.add(_Slide(7, RewindColors.violet, (t) => Stack(fit: StackFit.expand, children: [
            CustomPaint(painter: ScribblePainter(t, seed: 11, color: ink)),
            Padding(
              padding: const EdgeInsets.fromLTRB(26, 130, 26, 0),
              child: Column(children: [
                rise(t, 0, Text('Your year felt…', style: display(30, ink))),
                const SizedBox(height: 26),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final (i, m) in d.moods.take(6).indexed)
                      Transform.scale(
                        scale: ease(t, .5 + i * .25, .5),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                              horizontal: 14 + m.percent * .4, vertical: 8 + m.percent * .2),
                          decoration: BoxDecoration(
                              color: i == 0 ? ink : paper,
                              borderRadius: BorderRadius.circular(40)),
                          child: Text('${m.mood.name} ${m.percent}%',
                              style: body(14 + m.percent * .25, i == 0 ? paper : ink,
                                  weight: FontWeight.w800)),
                        ),
                      ),
                  ],
                ),
              ]),
            ),
          ]), share: true));
    }

    // 13. Time of day.
    s.add(_Slide(7, ink, (t) => Padding(
          padding: const EdgeInsets.fromLTRB(26, 110, 26, 0),
          child: Column(children: [
            rise(t, 0, Text(_dayLine(d.timeOfDay), textAlign: TextAlign.center, style: display(30, paper, height: 1.1))),
            const SizedBox(height: 30),
            SizedBox.square(
              dimension: 270,
              child: CustomPaint(painter: _ClockPainter(d.hours, ease(t, .6, 1.4))),
            ),
            const SizedBox(height: 18),
            rise(t, 1.8, Text('Busiest hour: ${_hour(_maxIndex(d.hours))}',
                style: body(16, RewindColors.sun, weight: FontWeight.w800))),
          ]),
        ), share: true));

    // 14. Listening age.
    if (d.listeningAge != null) {
      s.add(_Slide(8, paper, (t) => Stack(fit: StackFit.expand, children: [
            Align(
                alignment: Alignment.bottomCenter,
                child: pattern(PolarCheckerPainter(t, bg: paper), height: 260)),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 120, 28, 0),
              child: t < 2.4
                  ? rise(t, 0, Text('Age is just a number.\nSo don\'t take this personally.',
                      textAlign: TextAlign.center, style: display(28, ink, height: 1.15)))
                  : Column(children: [
                      Text('Your listening age', style: display(24, ink)),
                      Transform.scale(
                        scale: .4 + .6 * ease(t, 2.4, .7),
                        child: fitText('${d.listeningAge}', display(150, RewindColors.orange)),
                      ),
                      rise(t, 3.2, Text(_ageLine(d), textAlign: TextAlign.center,
                          style: body(16, ink, weight: FontWeight.w700))),
                      rise(t, 3.6, Text('Worked out from ${d.ageSongs} of your songs and the years they came out.',
                          textAlign: TextAlign.center, style: body(12, ink.withValues(alpha: .6)))),
                    ]),
            ),
          ]), share: true));
    }

    // 15. Records: the files.
    s.add(_Slide(8, RewindColors.sun, (t) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 110, 24, 0),
          child: Column(children: [
            rise(t, 0, Text('We pulled some of your files.', textAlign: TextAlign.center, style: display(28, ink, height: 1.1))),
            const SizedBox(height: 26),
            if (d.biggestDay case final b?)
              rise(t, .5, _file('Biggest music day', DateFormat('d MMM').format(b.day), '${b.plays} songs, about ${b.minutes} min')),
            rise(t, .9, _file('Longest streak', '${d.longestStreak} ${d.longestStreak == 1 ? 'day' : 'days'}', 'music every single day')),
            if (d.firstSong case final f?)
              rise(t, 1.3, _file('First song of ${d.year}', DateFormat('d MMM').format(f.at), '${f.song.title} · ${f.song.artist}')),
          ]),
        ), share: true));

    // 16. Discoveries.
    if ((d.newArtists ?? 0) > 0) {
      s.add(_Slide(6, ink, (t) => Stack(fit: StackFit.expand, children: [
            Align(alignment: Alignment.bottomCenter, child: pattern(StripesPainter(t, accent: RewindColors.teal), height: 240)),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  fitText('${d.newArtists}', display(140, RewindColors.teal)),
                  rise(t, .6, Text('new artists found their way to you this year.',
                      textAlign: TextAlign.center, style: display(24, paper, height: 1.15))),
                ]),
              ),
            ),
          ]), share: true));
    }

    // 17. Jam, only if they used it.
    if (d.usedJam) {
      s.add(_Slide(6, RewindColors.pink, (t) => Stack(fit: StackFit.expand, children: [
            CustomPaint(painter: RingsPainter(t, center: const Offset(.5, .5), fg: ink, accent: paper)),
            Center(
              child: Container(
                color: RewindColors.pink,
                padding: const EdgeInsets.all(18),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (d.jamSessions > 0) ...[
                    fitText('${d.jamSessions}', display(120, ink)),
                    Text(d.jamSessions == 1 ? 'Jam this year.' : 'Jams this year.', style: display(30, ink)),
                    if (d.jamSongs > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text('${d.jamSongs} ${d.jamSongs == 1 ? 'song' : 'songs'} heard together.',
                            style: body(17, ink, weight: FontWeight.w800)),
                      ),
                  ] else
                    Text('You jammed.', style: display(40, ink)),
                  const SizedBox(height: 8),
                  Text('Same song, same second, more than one phone. Music is better together.',
                      textAlign: TextAlign.center, style: body(16, ink, weight: FontWeight.w700)),
                ]),
              ),
            ),
          ])));
    }

    // 18. Jarvix's verdict.
    s.add(_Slide(6.5, ink, (t) => Center(
          child: Padding(
            padding: const EdgeInsets.all(30),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              rise(t, 0, Text('Jarvix has a verdict', style: body(16, RewindColors.orange, weight: FontWeight.w800))),
              const SizedBox(height: 16),
              rise(t, .5, Text('"${_verdict(d)}"', textAlign: TextAlign.center, style: display(28, paper, height: 1.15))),
            ]),
          ),
        ), share: true));

    // 19. The summary card.
    s.add(_Slide(12, ink, (t) => _summary(t, d), share: true));

    // 20. Features for you.
    s.add(_Slide(9, paper, (t) => _features(t, d)));
    return s;
  }

  Widget _guess(double t) {
    final d = widget.data;
    const paper = RewindColors.paper;
    return Stack(fit: StackFit.expand, children: [
      Align(alignment: Alignment.bottomCenter, child: pattern(StripesPainter(t), height: 120)),
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 110, 22, 0),
        child: Column(children: [
          Text(_guessed
              ? (_wrong.length >= 2 ? 'Close! It was this one.' : 'Nailed it. 🎯')
              : _wrong.isEmpty ? 'Make your pick.' : 'Nope. One more try.',
              style: display(26, paper)),
          const SizedBox(height: 20),
          for (final (i, s) in _choices.indexed) ...[
            rise(t, i * .12, GestureDetector(
              onTap: () => _pick(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _guessed && s.track.id == d.topSongs.first.track.id
                      ? RewindColors.teal
                      : RewindColors.ink,
                  border: Border.all(
                      color: _wrong.contains(i) ? RewindColors.pink : paper.withValues(alpha: .7),
                      width: 1.5),
                ),
                child: Row(children: [
                  _cover(s.art, 52),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(15, paper, weight: FontWeight.w800)),
                      Text(s.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(13, paper.withValues(alpha: .7))),
                    ]),
                  ),
                  if (_wrong.contains(i)) const Icon(Icons.close_rounded, color: RewindColors.pink),
                  if (_guessed && s.track.id == d.topSongs.first.track.id)
                    const Icon(Icons.check_rounded, color: RewindColors.ink),
                ]),
              ),
            )),
            const SizedBox(height: 10),
          ],
        ]),
      ),
    ]);
  }

  Widget _list(double t, String title, Color accent,
      List<(String?, String, String)> rows,
      {bool round = false}) {
    const paper = RewindColors.paper;
    return Stack(fit: StackFit.expand, children: [
      Align(alignment: Alignment.bottomRight, child: SizedBox(width: 120, child: pattern(StripesPainter(t, accent: accent), height: 300))),
      CustomPaint(painter: ScribblePainter(t, seed: title.length)),
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 110, 22, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            color: paper,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Text(title, style: display(26, RewindColors.ink)),
          ),
          const SizedBox(height: 20),
          for (final (i, r) in rows.indexed)
            Transform.translate(
              offset: Offset(-300 * (1 - ease(t, .3 + i * .18, .5)), 0),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(children: [
                  SizedBox(width: 28, child: Text('${i + 1}', style: display(24, paper))),
                  round ? ClipOval(child: _cover(r.$1, 62)) : _cover(r.$1, 62),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(r.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(17, paper, weight: FontWeight.w800)),
                      Text(r.$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: body(13, paper.withValues(alpha: .7))),
                    ]),
                  ),
                ]),
              ),
            ),
        ]),
      ),
    ]);
  }

  Widget _file(String label, String big, String small) => Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: RewindColors.paper,
          border: Border.all(color: RewindColors.ink, width: 2),
        ),
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
            child: Column(children: [
              Text(label, style: display(20, RewindColors.ink)),
              Text(small, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: body(13, RewindColors.ink)),
            ]),
          ),
          Container(
            width: double.infinity,
            color: RewindColors.violet,
            padding: const EdgeInsets.symmetric(vertical: 4),
            alignment: Alignment.center,
            child: Text(big.toUpperCase(), style: display(18, RewindColors.ink)),
          ),
        ]),
      );

  Widget _summary(double t, RewindData d) {
    const paper = RewindColors.paper, ink = RewindColors.ink;
    final nf = NumberFormat.decimalPattern('en_IN');
    final lang = d.languages.isEmpty ? null : _langName(d.languages.first.language);
    Widget col(String title, List<String> rows) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: body(11, ink.withValues(alpha: .6), weight: FontWeight.w700)),
            for (final (i, r) in rows.indexed)
              Text('${i + 1} $r', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: body(12.5, ink, weight: FontWeight.w800)),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 96, 26, 0),
      child: Column(children: [
        Transform.scale(
          scale: .85 + .15 * ease(t, 0, .8),
          child: Container(
            color: RewindColors.orange,
            padding: const EdgeInsets.all(10),
            child: Container(
              color: paper,
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                AspectRatio(aspectRatio: 1.5, child: SizedBox.expand(child: _cover(d.topArtists.first.art, null))),
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  col('Top artists', [for (final a in d.topArtists) a.name]),
                  const SizedBox(width: 8),
                  col('Top songs', [for (final s in d.topSongs.take(5)) s.title]),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Minutes listened', style: body(11, ink.withValues(alpha: .6), weight: FontWeight.w700)),
                    Text(nf.format(d.minutes), style: display(26, ink)),
                  ])),
                  if (lang != null)
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Top language', style: body(11, ink.withValues(alpha: .6), weight: FontWeight.w700)),
                      Text(lang, style: display(22, ink)),
                    ])),
                ]),
                const SizedBox(height: 8),
                Text('JARX REWIND ${d.year}', style: body(11, ink, weight: FontWeight.w900)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 18),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
              foregroundColor: paper, side: const BorderSide(color: paper)),
          onPressed: _saveTop50,
          icon: const Icon(Icons.playlist_add_rounded),
          label: Text('Save your Top ${d.topSongs.length} as a playlist'),
        ),
      ]),
    );
  }

  Widget _features(double t, RewindData d) {
    const ink = RewindColors.ink;
    // Every one opens its feature: Rewind closes, then the feature opens
    // from the app's own navigator.
    void go(Future<void> Function(BuildContext root) open) {
      final root = AppRouter.globalRouterKey.currentContext;
      Navigator.of(context).pop();
      if (root != null && root.mounted) unawaited(open(root));
    }

    final items = <(IconData, String, String, VoidCallback)>[
      (Icons.groups_rounded, 'JARX Jam', 'Play the same song on friends\' phones, in sync.', () => go(openJam)),
      (Icons.auto_awesome_rounded, 'Jarvix', 'Ask for a mood, a mix, or just say "pause".', () => go(openSaathiChat)),
      (Icons.videocam_rounded, 'Music videos', 'Watch the video of the song that\'s playing.', () => go((_) async {
            final said = await runAction({'do': 'video'});
            if (said != null) SnackbarService.showMessage(said);
          })),
      (Icons.bedtime_rounded, 'Sleep timer', 'Music stops on its own when you fall asleep.', () => go((root) async {
            await Navigator.of(root).push(MaterialPageRoute(builder: (_) => const TimerView()));
          })),
      (Icons.sports_esports_rounded, 'Jarvix Hop', 'The little game in the Arcade.', () => go((root) async => openJarvixHop(root))),
    ];
    return Stack(fit: StackFit.expand, children: [
      Align(alignment: Alignment.bottomCenter, child: pattern(DotsPainter(t), height: 140)),
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 110, 24, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          rise(t, 0, Text('For ${d.year + 1}: try these', style: display(30, ink))),
          const SizedBox(height: 18),
          for (final (i, f) in items.indexed)
            rise(t, .4 + i * .2, InkWell(
              onTap: f.$4,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  CircleAvatar(backgroundColor: RewindColors.orange, foregroundColor: ink, child: Icon(f.$1)),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(f.$2, style: body(17, ink, weight: FontWeight.w800)),
                      Text(f.$3, style: body(13, ink.withValues(alpha: .7))),
                    ]),
                  ),
                  const Icon(Icons.arrow_forward_rounded, color: ink),
                ]),
              ),
            )),
          const SizedBox(height: 12),
          rise(t, 1.6, Text('See you next December. 🎧', style: body(15, ink, weight: FontWeight.w700))),
        ]),
      ),
    ]);
  }

  static Widget _cover(String? url, double? size) => SizedBox(
        width: size,
        height: size,
        child: url == null
            ? Container(color: RewindColors.violet, child: const Icon(Icons.music_note_rounded))
            : LoadImageCached(imageUrl: url),
      );
}

String _langName(SongLanguage l) => switch (l) {
      SongLanguage.hindi => 'Hindi',
      SongLanguage.english => 'English',
      SongLanguage.punjabi => 'Punjabi',
      SongLanguage.other => 'Other',
    };

int _maxIndex(List<int> v) {
  var best = 0;
  for (var i = 1; i < v.length; i++) {
    if (v[i] > v[best]) best = i;
  }
  return best;
}

String _hour(int h) => '${h % 12 == 0 ? 12 : h % 12} ${h < 12 ? 'a.m.' : 'p.m.'}';

String _dayLine(String part) => switch (part) {
      'morning' => 'Early bird. Your music starts with the sun.',
      'afternoon' => 'Afternoon person. Lunch, then a playlist.',
      'evening' => 'Evenings belong to your music.',
      _ => 'Night owl. Your best songs come out after dark. 🦉',
    };

String _ageLine(RewindData d) {
  final decade = (d.medianYear! ~/ 10) * 10;
  return d.listeningAge! > d.year - 2000 + 22
      ? 'Your songs mostly come from the ${decade}s. An old soul, clearly.'
      : 'Your songs mostly come from the ${decade}s. Young at heart.';
}

/// A one-liner from Jarvix, made on the phone from the year.
String _verdict(RewindData d) {
  final a = d.topArtists.first.name;
  final top = d.topSongs.first;
  if (d.timeOfDay == 'night') {
    return '$a at 2 a.m. again? I\'m not judging. Okay, a little.';
  }
  if (top.plays >= 50) {
    return '${top.title}, ${top.plays} times. At this point it should pay you rent.';
  }
  if (d.languages.length >= 3) {
    return 'Hindi, English, Punjabi… your playlists need a passport.';
  }
  return '${d.minutes} minutes and $a still tops it. Loyalty level: legendary.';
}

/// Plays per hour as bars around a clock face.
class _ClockPainter extends CustomPainter {
  _ClockPainter(this.hours, this.k);
  final List<int> hours;
  final double k;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r0 = size.width * .22, r1 = size.width * .5;
    final most = hours.reduce(math.max).clamp(1, 1 << 30);
    final p = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 7;
    canvas.drawCircle(c, r0 - 6, Paint()..color = RewindColors.paper.withValues(alpha: .08));
    for (var h = 0; h < 24; h++) {
      final a = -math.pi / 2 + h * 2 * math.pi / 24;
      final len = (r1 - r0) * hours[h] / most * k;
      final dir = Offset(math.cos(a), math.sin(a));
      p.color = hours[h] == most ? RewindColors.sun : RewindColors.paper.withValues(alpha: .75);
      canvas.drawLine(c + dir * r0, c + dir * (r0 + 4 + len), p);
    }
    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (final (h, label) in [(0, '12a'), (6, '6a'), (12, '12p'), (18, '6p')]) {
      final a = -math.pi / 2 + h * 2 * math.pi / 24;
      tp.text = TextSpan(text: label, style: const TextStyle(color: RewindColors.paper, fontSize: 11));
      tp.layout();
      tp.paint(canvas, c + Offset(math.cos(a), math.sin(a)) * (r0 - 22) - Offset(tp.width / 2, tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_ClockPainter o) => o.k != k;
}
