// Christmas snow (admin switch "Christmas snow", RewindFlag.christmas): a mild
// snowfall over the main tabs. Each flake's place is worked out from the
// time alone, so a dropped frame never makes it jump or stutter; three depth
// layers are three draw calls per frame. It stops while the full player
// covers it, when the app is in the background and when the phone asks for
// fewer animations.

import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:Bloomee/blocs/player_overlay/player_overlay_cubit.dart';
import 'package:Bloomee/services/rewind/rewind_flag.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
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
  Duration _base = Duration.zero, _last = Duration.zero;

  void _tick(Duration elapsed) {
    _last = elapsed;
    _time.value = (_base + elapsed).inMicroseconds / 1e6;
  }

  void _sync() {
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
              size: Size.infinite,
              painter: SnowPainter(_flakes, _time),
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
  SnowPainter(this.flakes, this.time) : super(repaint: time) {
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
  }

  @override
  bool shouldRepaint(SnowPainter old) => old.flakes != flakes;
}
