// New Year's Eve (admin switch "Christmas"): at 11:59 pm on 31 Dec JARX
// opens a 60-second countdown with fireworks, then "Happy New Year" and a
// button to the user's Rewind. Every spark's place comes from the time
// alone (no per-frame state), like the snow. A long press on the Christmas
// card shows a 10-second preview.

import 'dart:async';
import 'dart:math' as math;

import 'package:Bloomee/routes/app_router.dart';
import 'package:Bloomee/screens/screen/rewind/rewind_screen.dart';
import 'package:Bloomee/services/rewind/rewind_data.dart' show rewindEnough;
import 'package:Bloomee/services/rewind/rewind_flag.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// When the countdown opens on [now]'s New Year's Eve: 11:59:00 pm, 31 Dec.
DateTime countdownStart(DateTime now) => DateTime(now.year, 12, 31, 23, 59);

/// Whether [now] is in the countdown minute or the first minute after it.
bool inCountdown(DateTime now) {
  final start = countdownStart(now.month == 1 ? DateTime(now.year - 1) : now);
  return !now.isBefore(start) && now.isBefore(start.add(const Duration(minutes: 2)));
}

bool _open = false;

Future<void> openNewYearCountdown(BuildContext context, {bool preview = false}) async {
  if (_open) return;
  _open = true;
  final now = DateTime.now();
  final midnight = preview
      ? now.add(const Duration(seconds: 10))
      : DateTime(now.month == 1 ? now.year : now.year + 1);
  await Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
    opaque: true,
    transitionDuration: const Duration(milliseconds: 500),
    pageBuilder: (_, __, ___) => _NewYearScreen(midnight: midnight, preview: preview),
    transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
  ));
  _open = false;
}

/// Opens the countdown at 11:59 pm on 31 Dec while Christmas is on (and
/// right away if the app is opened during that minute).
class NewYearHost extends StatefulWidget {
  const NewYearHost({super.key});
  @override
  State<NewYearHost> createState() => _NewYearHostState();
}

class _NewYearHostState extends State<NewYearHost> {
  Timer? _timer;

  void _plan() {
    _timer?.cancel();
    if (!RewindFlag.christmas.value) return;
    final now = DateTime.now();
    void open() {
      final ctx = AppRouter.globalRouterKey.currentContext;
      if (ctx != null && ctx.mounted && RewindFlag.christmas.value) openNewYearCountdown(ctx);
    }

    if (inCountdown(now)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => open());
      return;
    }
    final start = countdownStart(now);
    // ponytail: only plans when the start is less than a day away (the
    // timer would otherwise sit for weeks); the app re-plans on every start
    // and when the switch changes.
    final wait = start.difference(now);
    if (wait.isNegative || wait > const Duration(days: 1)) return;
    _timer = Timer(wait, open);
  }

  @override
  void initState() {
    super.initState();
    RewindFlag.christmas.addListener(_plan);
    _plan();
  }

  @override
  void dispose() {
    RewindFlag.christmas.removeListener(_plan);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

class _NewYearScreen extends StatefulWidget {
  const _NewYearScreen({required this.midnight, required this.preview});
  final DateTime midnight;
  final bool preview;
  @override
  State<_NewYearScreen> createState() => _NewYearScreenState();
}

class _NewYearScreenState extends State<_NewYearScreen> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((_) => _now.value = DateTime.now());
  final _now = ValueNotifier(DateTime.now());
  int _lastSecond = -1;

  /// "Watch your Rewind" only when that Rewind would show on Home.
  bool _rewind = false;

  @override
  void initState() {
    super.initState();
    final y = RewindFlag.year.value;
    final ended = (widget.preview ? DateTime.now().year + 1 : widget.midnight.year) - 1;
    if (y == ended) {
      rewindEnough(y!).then((ok) {
        if (mounted) setState(() => _rewind = ok);
      });
    }
    _ticker.start();
    _now.addListener(_tick);
  }

  void _tick() {
    final left = widget.midnight.difference(_now.value).inSeconds;
    if (left != _lastSecond && left >= 0 && left <= 10) HapticFeedback.lightImpact();
    if (left != _lastSecond && left == 0) HapticFeedback.heavyImpact();
    _lastSecond = left;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _now.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The new year is the one midnight starts (the preview pretends).
    final year = widget.preview ? DateTime.now().year + 1 : widget.midnight.year;
    return Scaffold(
      backgroundColor: const Color(0xFF0A0816),
      body: ValueListenableBuilder<DateTime>(
        valueListenable: _now,
        builder: (context, now, _) {
          final ms = widget.midnight.difference(now).inMilliseconds;
          final done = ms <= 0;
          final secs = (ms / 1000).ceil();
          // Fireworks start 10 s before midnight and get busier after it.
          final t = -ms / 1000.0;
          return Stack(fit: StackFit.expand, children: [
            RepaintBoundary(child: CustomPaint(painter: FireworksPainter(t))),
            SafeArea(
              child: Column(children: [
                Align(
                  alignment: Alignment.topRight,
                  child: IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white70),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                const Spacer(flex: 3),
                if (!done) ...[
                  Text(_clock(secs),
                      style: const TextStyle(color: Colors.white, fontSize: 96, fontWeight: FontWeight.w900, fontFeatures: [FontFeature.tabularFigures()])),
                  Text('seconds to $year', style: const TextStyle(color: Color(0xFFD8D0E6), fontSize: 20)),
                ] else ...[
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: .4, end: 1),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.elasticOut,
                    builder: (context, k, child) => Transform.scale(scale: k, child: child),
                    child: Column(children: [
                      const Text('Happy New Year', style: TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w900)),
                      Text('$year', style: const TextStyle(color: Color(0xFFFF7A29), fontSize: 110, fontWeight: FontWeight.w900, height: 1)),
                    ]),
                  ),
                ],
                const Spacer(flex: 2),
                if (_rewind) Padding(
                  padding: const EdgeInsets.fromLTRB(32, 0, 32, 40),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFFF7A29),
                        foregroundColor: const Color(0xFF131113),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () {
                        final root = AppRouter.globalRouterKey.currentContext;
                        Navigator.of(context).pop();
                        if (root != null && root.mounted) openRewind(root, year - 1);
                      },
                      child: Text('Watch your Rewind ${year - 1}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ),
              ]),
            ),
          ]);
        },
      ),
    );
  }

  static String _clock(int secs) => secs >= 60 ? '1:00' : '0:${secs.toString().padLeft(2, '0')}';
}

/// Fireworks at [t] seconds after midnight (negative before). A burst every
/// 1.6 s from 10 s before, every 0.45 s after; each lasts 2.4 s.
class FireworksPainter extends CustomPainter {
  FireworksPainter(this.t);
  final double t;
  static const _colors = [Color(0xFFFFC83C), Color(0xFFFF5A78), Color(0xFF78C8FF), Color(0xFFFF7A29), Color(0xFFB4FF96), Colors.white];

  /// The bursts alive at [t]: (start time, index).
  static Iterable<(double, int)> bursts(double t) sync* {
    for (var i = 0;; i++) {
      final start = i < 7 ? -10 + i * 1.6 : 1.2 + (i - 7) * 0.45 - 1.2;
      if (start > t) return;
      if (t - start < 2.4) yield (start, i);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (t < -10) return;
    for (final (start, i) in bursts(t)) {
      final r = math.Random(i * 7919);
      final age = t - start;
      final c = Offset(size.width * (.15 + r.nextDouble() * .7), size.height * (.12 + r.nextDouble() * .4));
      final color = _colors[i % _colors.length];
      final fade = (1 - age / 2.4).clamp(0.0, 1.0);
      final reach = size.shortestSide * (.18 + r.nextDouble() * .12) * Curves.easeOutCubic.transform((age / 1.2).clamp(0.0, 1.0));
      final paint = Paint()
        ..color = color.withValues(alpha: fade)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      const n = 28;
      final drop = 40 * age * age; // they sag as they fade
      for (var k = 0; k < n; k++) {
        final a = 2 * math.pi * k / n + i;
        final tip = c + Offset(math.cos(a) * reach, math.sin(a) * reach + drop);
        final tail = c + Offset(math.cos(a) * reach * .72, math.sin(a) * reach * .72 + drop * .8);
        canvas.drawLine(tail, tip, paint);
      }
      if (age < .25) {
        canvas.drawCircle(c, 30 * (1 - age / .25), Paint()..color = Colors.white.withValues(alpha: .6 * (1 - age / .25)));
      }
    }
  }

  @override
  bool shouldRepaint(FireworksPainter old) => old.t != t;
}
