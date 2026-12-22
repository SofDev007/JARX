import 'package:Bloomee/core/edition.dart';
// Christmas snow (admin switch "Christmas", RewindFlag.christmas).
//
// Where (owner, 13 Dec 2026): ONLY the Home tab, the Library tab itself (not
// a playlist inside it) and Search while typing (not over the results).
//
// The mild snowfall: each flake's place is worked out from the time alone,
// so a dropped frame never makes it jump; three depth layers = three draw
// calls a frame. It stops while the full player covers it, in the background
// and when the phone asks for fewer animations.
//
// Shaking (jarx-releases/mockups/home-card-63/shake-tip.html, copied 1:1):
// two quick shakes → ~420 fast flakes fall and pile up on the top edges of
// the Home card and tiles ([SnowLedge]) and the screen's bottom. Shaking on
// → more snow falls, the pile stays the same size. 5 s after the build-up
// that follows the last shake the pile fades. Still shaking at 15 s → back
// to the mild snow; a new storm only after 3 s without shaking.

import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:Bloomee/blocs/player_overlay/player_overlay_cubit.dart';
import 'package:Bloomee/services/db/dao/settings_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';
import 'package:Bloomee/services/rewind/rewind_flag.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

/// Search sets this while its suggestions are open (the user is typing).
final snowWhileTyping = ValueNotifier<bool>(false);

/// Whether snow falls on the screen at [path].
bool snowOnPath(String path, {required bool typing}) =>
    path == '/Explore' || path == '/Library' || (path == '/Search' && typing);

class SnowfallHost extends StatelessWidget {
  const SnowfallHost({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([
          RewindFlag.christmas,
          snowWhileTyping,
          GoRouter.of(context).routerDelegate,
        ]),
        builder: (context, _) {
          final path =
              GoRouter.of(context).routerDelegate.currentConfiguration.uri.path;
          if (!RewindFlag.christmas.value ||
              MediaQuery.of(context).disableAnimations ||
              !snowOnPath(path, typing: snowWhileTyping.value)) {
            return const SizedBox.shrink();
          }
          return BlocBuilder<PlayerOverlayCubit, bool>(
            builder: (context, playerOpen) => Snowfall(running: !playerOpen),
          );
        },
      );
}

// ── Ledges: where shaken snow piles up ─────────────────────────────────────

/// Snow from a shake piles up on [child]'s top edge.
class SnowLedge extends StatefulWidget {
  const SnowLedge({super.key, required this.child});
  final Widget child;

  @override
  State<SnowLedge> createState() => _SnowLedgeState();
}

class _SnowLedgeState extends State<SnowLedge> {
  static final all = <_SnowLedgeState>{};

  @override
  void initState() {
    super.initState();
    all.add(this);
  }

  @override
  void dispose() {
    all.remove(this);
    super.dispose();
  }

  /// This ledge's rect on screen, or null when it isn't showing (another
  /// tab: its branch is offstage with tickers off).
  Rect? get rect {
    if (!mounted || !TickerMode.getNotifier(context).value) return null;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

// ── The shake rules (pure, tested) ─────────────────────────────────────────

enum ShakeResult { none, single, start, more }

/// The owner's shake rules, in seconds.
class ShakeRules {
  static const double build = 2.5, hold = 5, fade = 1.6, max = 15, gap = 3, pair = 1.5;

  final _shakes = <double>[];
  double _lastShake = -1e9;
  bool needGap = false;

  /// The storm running: when it started, the last shake, a forced end.
  double? t0;
  double _last = 0;
  double? _forcedEnd;

  bool get storming => t0 != null;

  double get fadeAt => _forcedEnd ?? min(_last + build + hold, t0! + max);

  ShakeResult onShake(double now) {
    _lastShake = now;
    if (needGap) return ShakeResult.none; // shaking straight past 15 s
    if (storming && now - t0! >= max) {
      _forcedEnd ??= now;
      needGap = true;
      return ShakeResult.none;
    }
    if (storming && now < fadeAt) {
      _last = now;
      return ShakeResult.more;
    }
    _shakes.removeWhere((s) => now - s >= pair);
    _shakes.add(now);
    if (_shakes.length >= 2) {
      _shakes.clear();
      t0 = now;
      _last = now;
      _forcedEnd = null;
      return ShakeResult.start;
    }
    return ShakeResult.single;
  }

  /// True when only one shake came (no second within [pair] s): the tip
  /// then says "Want more snow?".
  bool singleExpired(double now) =>
      _shakes.length == 1 && now - _shakes.first >= pair && !storming;

  void clearSingle() => _shakes.clear();

  /// How visible the storm and its pile are (0-1); ends the storm when gone.
  double tick(double now) {
    if (needGap && now - _lastShake > gap) needGap = false;
    if (!storming) return 0;
    if (now >= t0! + max) _forcedEnd ??= now;
    final a = now < fadeAt ? 1.0 : (1 - (now - fadeAt) / fade).clamp(0.0, 1.0);
    if (a <= 0) t0 = null;
    return a;
  }
}

// ── The storm (pure, tested) ───────────────────────────────────────────────

class StormFlake {
  StormFlake(this.x, this.y, this.r, this.v, this.p);
  double x, y;
  final double r, v, p;
}

/// Heavy flakes falling and piling on ledges; [piles] are 3 px columns.
class SnowStorm {
  static const col = 3.0, maxPile = 14.0;
  final _rand = Random();
  final flakes = <StormFlake>[];
  final piles = <Object, Float32List>{};

  void addFlakes(int n, double width) {
    for (var i = 0; i < n; i++) {
      flakes.add(StormFlake(_rand.nextDouble() * width, -_rand.nextDouble() * 260,
          1.4 + _rand.nextDouble() * 2.4, 240 + _rand.nextDouble() * 160, _rand.nextDouble() * 6));
    }
  }

  static double swayX(StormFlake f, double t) => f.x + sin(t / 0.7 + f.p) * 10;

  /// Moves the flakes [dt] s on; a flake crossing a ledge's top (or its
  /// pile) lands and adds to the pile.
  void step(double dt, double t, double height, Map<Object, Rect> ledges) {
    for (final e in ledges.entries) {
      final n = max(1, ((e.value.width - 8) / col).ceil());
      if (piles[e.key]?.length != n) piles[e.key] = Float32List(n);
    }
    flakes.removeWhere((f) {
      f.y += f.v * dt;
      final x = swayX(f, t);
      for (final e in ledges.entries) {
        final r = e.value, x0 = r.left + 4, x1 = r.right - 4;
        if (x <= x0 || x >= x1) continue;
        final pile = piles[e.key]!;
        final k = ((x - x0) / col).floor().clamp(0, pile.length - 1);
        final top = r.top - pile[k];
        if (f.y >= top && f.y - f.v * dt < top + 3) {
          for (var j = -2; j <= 2; j++) {
            final i = k + j;
            if (i >= 0 && i < pile.length) {
              pile[i] = min(maxPile, pile[i] + (3 - j.abs()) * 0.55);
            }
          }
          return true;
        }
      }
      return f.y > height + 10;
    });
  }
}

// ── The snow widget ────────────────────────────────────────────────────────

class Snowfall extends StatefulWidget {
  const Snowfall({super.key, this.running = true, this.flakes = 46});
  final bool running;
  final int flakes;

  @override
  State<Snowfall> createState() => _SnowfallState();
}

class _SnowfallState extends State<Snowfall>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _time = ValueNotifier<double>(0);
  late final _flakes = makeFlakes(widget.flakes, Random(24));
  final _paintKey = GlobalKey();
  Duration _base = Duration.zero, _last = Duration.zero;
  double _prevT = 0;
  StreamSubscription<dynamic>? _shakes;

  static final rules = ShakeRules();
  SnowStorm? _storm;
  double _stormAlpha = 0;
  Map<Object, Rect> _ledgeRects = const {};

  void _listenShakes(bool on) {
    if (on && _shakes == null) {
      _shakes = const EventChannel('jarx/shake').receiveBroadcastStream().listen((_) => _onShake(), onError: (_) {});
    } else if (!on && _shakes != null) {
      _shakes!.cancel();
      _shakes = null;
    }
  }

  void _onShake() {
    final now = _time.value;
    final w = context.size?.width ?? 400;
    switch (rules.onShake(now)) {
      case ShakeResult.start:
        HapticFeedback.mediumImpact();
        _storm = SnowStorm()..addFlakes(420, w);
        ShakeTip.stormDone();
      case ShakeResult.more:
        _storm?.addFlakes(90, w);
      case ShakeResult.single || ShakeResult.none:
        break;
    }
  }

  void _tick(Duration elapsed) {
    _last = elapsed;
    final t = (_base + elapsed).inMicroseconds / 1e6;
    final dt = (t - _prevT).clamp(0.0, 0.033);
    _prevT = t;
    if (rules.singleExpired(t)) {
      rules.clearSingle();
      ShakeTip.single();
    }
    _stormAlpha = rules.tick(t);
    final storm = _storm;
    if (storm != null) {
      if (!rules.storming) {
        _storm = null;
      } else {
        _ledgeRects = _ledges();
        final h = context.size?.height ?? 800;
        storm.step(dt, t, h, _ledgeRects);
      }
    }
    _time.value = t;
  }

  /// The ledges' rects in this widget's space, plus the bottom edge.
  Map<Object, Rect> _ledges() {
    final box = _paintKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return const {};
    final origin = box.localToGlobal(Offset.zero);
    final out = <Object, Rect>{};
    for (final l in _SnowLedgeState.all) {
      final r = l.rect;
      if (r == null) continue;
      final local = r.shift(-origin);
      if (local.bottom > 0 && local.top < box.size.height) out[l] = local;
    }
    out[_bottom] = Rect.fromLTWH(0, box.size.height - 2, box.size.width, 2);
    return out;
  }

  static final _bottom = Object();

  void _sync() {
    _listenShakes(widget.running);
    if (widget.running && !_ticker.isActive) {
      _ticker.start();
    } else if (!widget.running && _ticker.isActive) {
      _base += _last; // carry on from the same moment
      _last = Duration.zero;
      _ticker.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    _prevT = 0;
    _sync();
  }

  @override
  void didUpdateWidget(Snowfall old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _listenShakes(false);
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(seconds: 3), // snow starts softly
            builder: (context, fade, child) =>
                Opacity(opacity: fade, child: child),
            child: CustomPaint(
              key: _paintKey,
              size: Size.infinite,
              painter: SnowPainter(_flakes, _time,
                  storm: () => (_storm, _stormAlpha, _ledgeRects)),
            ),
          ),
        ),
      );
}

/// One flake: where it starts (0-1 of the screen), how fast it falls
/// (px/s), how far and how fast it sways, and which depth layer it is in.
typedef Flake = ({
  double x,
  double y,
  double speed,
  double sway,
  double swaySpeed,
  double phase,
  int layer
});

/// Size (logical px) and whiteness of the far, middle and near layers.
const snowLayers = [(size: 1.6, alpha: 0.35), (size: 2.4, alpha: 0.55), (size: 3.4, alpha: 0.8)];

List<Flake> makeFlakes(int n, Random r) => [
      for (var i = 0; i < n; i++)
        () {
          final layer = i % 3 == 2 ? 2 : (i % 3); // a third in each layer
          return (
            x: r.nextDouble(),
            y: r.nextDouble(),
            speed: [16.0, 26.0, 40.0][layer] * (0.8 + r.nextDouble() * 0.4),
            sway: 6 + r.nextDouble() * 16,
            swaySpeed: 0.3 + r.nextDouble() * 0.5,
            phase: r.nextDouble() * pi * 2,
            layer: layer,
          );
        }()
    ];

/// Where [f] is at [t] seconds on a [size] screen.
Offset flakeAt(Flake f, double t, Size size) {
  final h = size.height + 20;
  final y = (f.y * h + f.speed * t) % h - 10;
  final x = (f.x * size.width + f.sway * sin(f.swaySpeed * t + f.phase) + 4 * t) %
      size.width;
  return Offset(x, y);
}

class SnowPainter extends CustomPainter {
  SnowPainter(this.flakes, this.time, {this.storm}) : super(repaint: time) {
    for (var l = 0; l < 3; l++) {
      final n = flakes.where((f) => f.layer == l).length;
      _points.add(Float32List(n * 2));
      _paints.add(Paint()
        ..color = Colors.white.withValues(alpha: snowLayers[l].alpha)
        ..strokeWidth = snowLayers[l].size
        ..strokeCap = StrokeCap.round);
    }
  }

  final List<Flake> flakes;
  final ValueNotifier<double> time;
  final (SnowStorm?, double, Map<Object, Rect>) Function()? storm;
  final _points = <Float32List>[];
  final _paints = <Paint>[];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = time.value;
    final fill = [0, 0, 0];
    for (final f in flakes) {
      final p = flakeAt(f, t, size);
      final i = fill[f.layer]++;
      _points[f.layer][i * 2] = p.dx;
      _points[f.layer][i * 2 + 1] = p.dy;
    }
    for (var l = 0; l < 3; l++) {
      canvas.drawRawPoints(PointMode.points, _points[l], _paints[l]);
    }
    final (s, alpha, ledges) = storm?.call() ?? (null, 0.0, const <Object, Rect>{});
    if (s == null || alpha <= 0) return;
    // Falling flakes in three sizes (one draw call each).
    final buckets = [<double>[], <double>[], <double>[]];
    for (final f in s.flakes) {
      if (f.y < -5) continue;
      final b = f.r < 2.2 ? 0 : (f.r < 3.0 ? 1 : 2);
      buckets[b]..add(SnowStorm.swayX(f, t))..add(f.y);
    }
    for (var b = 0; b < 3; b++) {
      canvas.drawRawPoints(
          PointMode.points,
          Float32List.fromList(buckets[b]),
          Paint()
            ..color = Colors.white.withValues(alpha: .9 * alpha)
            ..strokeWidth = [3.6, 5.2, 7.0][b]
            ..strokeCap = StrokeCap.round);
    }
    // The piles.
    final pilePaint = Paint()..color = Colors.white.withValues(alpha: .95 * alpha);
    for (final e in ledges.entries) {
      final pile = s.piles[e.key];
      if (pile == null) continue;
      final r = e.value, x0 = r.left + 4;
      final path = Path()..moveTo(x0, r.top);
      for (var k = 0; k < pile.length; k++) {
        path.lineTo(x0 + k * SnowStorm.col, r.top - pile[k]);
      }
      path
        ..lineTo(r.right - 4, r.top)
        ..close();
      canvas.drawPath(path, pilePaint);
    }
  }

  @override
  bool shouldRepaint(SnowPainter old) => old.flakes != flakes;
}

// ── The shake tip's state (the tip itself: christmas/shake_tip.dart) ───────

class ShakeTip {
  ShakeTip._();

  /// 0 = hidden, 1 = "Shake your phone twice…", 2 = "Want more snow?…".
  static final stage = ValueNotifier<int>(0);
  static bool? _done;
  static bool _shownThisRun = false;

  /// Home calls this when Christmas is on: tip 1, once per app start, until
  /// the person has made it snow once.
  static Future<void> offer() async {
    if (_shownThisRun || kMomEdition) return; // MOM edition: no tips
    _shownThisRun = true;
    try {
      _done ??= (await SettingsDAO(DBProvider.db).getSettingStr('shakeTipDone')) == '1';
    } catch (_) {
      _done ??= false;
    }
    if (!_done!) stage.value = 1;
  }

  /// One shake and no second: tip 2.
  static void single() {
    if (_done != true) stage.value = 2;
  }

  /// It snowed: no more tips.
  static void stormDone() {
    stage.value = 0;
    if (_done == true) return;
    _done = true;
    SettingsDAO(DBProvider.db).putSettingStr('shakeTipDone', '1').catchError((_) {});
  }
}
