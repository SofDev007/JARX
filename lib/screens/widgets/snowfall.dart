// Christmas snow (admin switch "Christmas snow", RewindFlag.christmas): a mild
// snowfall over the main tabs. Each flake's place is worked out from the
// time alone, so a dropped frame never makes it jump or stutter; three depth
// layers are three draw calls per frame. It stops while the full player
// covers it, when the app is in the background and when the phone asks for
// fewer animations. Shaking the phone throws up a swirl of snow.

import 'dart:async';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:Bloomee/blocs/player_overlay/player_overlay_cubit.dart';
import 'package:Bloomee/services/rewind/rewind_flag.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

class SnowfallHost extends StatelessWidget {
  const SnowfallHost({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: RewindFlag.christmas,
        builder: (context, on, _) {
          if (!on || MediaQuery.of(context).disableAnimations) {
            return const SizedBox.shrink();
          }
          return BlocBuilder<PlayerOverlayCubit, bool>(
            builder: (context, playerOpen) =>
                Snowfall(running: !playerOpen),
          );
        },
      );
}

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
  late final _burst = makeBurst(120, Random(5));
  final _burstAt = ValueNotifier<double>(-100);
  Duration _base = Duration.zero, _last = Duration.zero;
  StreamSubscription<dynamic>? _shakes;

  /// Shaking the phone: a big swirl of snow (Android's accelerometer is
  /// read only while this listens: snow on screen, player closed).
  void _listenShakes(bool on) {
    if (on && _shakes == null) {
      _shakes = const EventChannel('jarx/shake').receiveBroadcastStream().listen((_) {
        if (_time.value - _burstAt.value < 2) return; // one swirl at a time
        HapticFeedback.mediumImpact();
        _burstAt.value = _time.value;
      }, onError: (_) {});
    } else if (!on && _shakes != null) {
      _shakes!.cancel();
      _shakes = null;
    }
  }

  void _tick(Duration elapsed) {
    _last = elapsed;
    _time.value = (_base + elapsed).inMicroseconds / 1e6;
  }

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
    _burstAt.dispose();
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
              size: Size.infinite,
              painter: SnowPainter(_flakes, _time, burst: _burst, burstAt: _burstAt),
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

/// A flake of the shake swirl: where it starts (0-1), how high it's thrown
/// (share of the screen), how it swirls, its layer.
typedef BurstFlake = ({double x, double y, double lift, double swirl, double phase, double fall, int layer});

List<BurstFlake> makeBurst(int n, Random r) => [
      for (var i = 0; i < n; i++)
        (
          x: r.nextDouble(),
          y: 0.55 + r.nextDouble() * 0.45,
          lift: 0.35 + r.nextDouble() * 0.45,
          swirl: 18 + r.nextDouble() * 40,
          phase: r.nextDouble() * pi * 2,
          fall: 30 + r.nextDouble() * 40,
          layer: i % 3,
        )
    ];

/// How long a swirl lasts (s).
const burstSeconds = 4.5;

/// Where swirl flake [f] is [age] seconds after the shake, and how visible
/// (0-1). Thrown up for 0.9 s, then drifting down like snow, fading out.
({Offset at, double alpha}) burstAt(BurstFlake f, double age, Size size) {
  final up = Curves.easeOutQuad.transform((age / 0.9).clamp(0.0, 1.0));
  final y = size.height * (f.y - f.lift * up) + f.fall * max(0.0, age - 0.9);
  final calm = 1 - age / burstSeconds;
  final x = (f.x * size.width + f.swirl * sin(age * 2.2 + f.phase) * calm) % size.width;
  final alpha = age < 3 ? 1.0 : (1 - (age - 3) / (burstSeconds - 3)).clamp(0.0, 1.0);
  return (at: Offset(x, y), alpha: alpha);
}

class SnowPainter extends CustomPainter {
  SnowPainter(this.flakes, this.time, {this.burst = const [], ValueNotifier<double>? burstAt})
      : _burstAtN = burstAt ?? ValueNotifier(-100),
        super(repaint: time) {
    for (var l = 0; l < 3; l++) {
      _burstPoints.add(Float32List(burst.where((f) => f.layer == l).length * 2));
    }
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
  final List<BurstFlake> burst;
  final ValueNotifier<double> _burstAtN;
  final _burstPoints = <Float32List>[];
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
    final age = t - _burstAtN.value;
    if (age >= 0 && age < burstSeconds && burst.isNotEmpty) {
      final fill = [0, 0, 0];
      var alpha = 1.0;
      for (final f in burst) {
        final b = burstAt(f, age, size);
        alpha = b.alpha;
        final i = fill[f.layer]++;
        _burstPoints[f.layer][i * 2] = b.at.dx;
        _burstPoints[f.layer][i * 2 + 1] = b.at.dy;
      }
      for (var l = 0; l < 3; l++) {
        canvas.drawRawPoints(
            PointMode.points,
            _burstPoints[l],
            Paint()
              ..color = Colors.white.withValues(alpha: snowLayers[l].alpha * alpha)
              ..strokeWidth = snowLayers[l].size * 1.2
              ..strokeCap = StrokeCap.round);
      }
    }
  }

  @override
  bool shouldRepaint(SnowPainter old) => old.flakes != flakes;
}
