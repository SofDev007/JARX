// The ONE Home card (owner, 13 Dec 2026; preview
// jarx-releases/mockups/home-card-63/v2.html): Rewind and Christmas / New Year
// as pages of a sticky stacked slider. The next page waits stacked behind the
// front one; a drag sticks to the finger, a release snaps with a small
// bounce, pulling past an end stretches like rubber. It moves on by itself
// every 30 s until touched. Christmas adds the fairy lights on top, and the
// candy-cane shake tip floats under the card. On the person's birthday the
// Birthday page leads (birthday_card.dart); this is also where Home asks for
// the birthday once (people who were using JARX before 64).

import 'dart:async';
import 'dart:math' as math;

import 'package:Bloomee/screens/screen/rewind/rewind_screen.dart' show RewindPage;
import 'package:Bloomee/screens/widgets/birthday/birthday_card.dart';
import 'package:Bloomee/screens/widgets/birthday/birthday_sheet.dart';
import 'package:Bloomee/services/birthday/birthday.dart';
import 'package:Bloomee/screens/widgets/christmas/christmas_card.dart';
import 'package:Bloomee/screens/widgets/christmas/fairy_lights.dart';
import 'package:Bloomee/screens/widgets/snowfall.dart';
import 'package:Bloomee/services/rewind/rewind_data.dart' show rewindEnough;
import 'package:Bloomee/services/rewind/rewind_flag.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

enum HomePage { birthday, rewind, christmas }

/// The card's pages in order: the birthday always first. 'auto': Rewind
/// first until 26 Dec, from 27 Dec (New Year countdown) Christmas / New Year
/// first.
List<HomePage> homeCardPages(
    {required bool rewind,
    required bool christmas,
    required String order,
    required DateTime now,
    bool birthday = false}) {
  final newYearTime = !(now.month == 12 && now.day <= 26);
  final christmasFirst = order == 'christmas' || (order == 'auto' && newYearTime);
  return [
    if (birthday) HomePage.birthday,
    if (christmas && christmasFirst) HomePage.christmas,
    if (rewind) HomePage.rewind,
    if (christmas && !christmasFirst) HomePage.christmas,
  ];
}

/// Fairy lights (Christmas) + the card. Nothing when there is no page.
class HomeFeatureCard extends StatelessWidget {
  const HomeFeatureCard({super.key, required this.tipLink});
  final LayerLink tipLink;

  static bool _askTried = false;

  /// Once per app start, a few seconds after Home shows: the birthday sheet
  /// for people who never answered (only when nothing else is on top).
  static void _maybeAskBirthday(BuildContext context) {
    if (_askTried) return;
    _askTried = true;
    Future.delayed(const Duration(seconds: 4), () async {
      if (!context.mounted || !await Birthday.shouldAsk() || !context.mounted) return;
      if (ModalRoute.of(context)?.isCurrent == false) return;
      await showBirthdaySheet(context, fromHome: true);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge(
            [RewindFlag.year, RewindFlag.christmas, RewindFlag.homeCardOrder, Birthday.date]),
        builder: (context, _) {
          _maybeAskBirthday(context);
          final year = RewindFlag.year.value;
          final christmas = RewindFlag.christmas.value;
          if (christmas) {
            // After this frame: the tip's own widget must not rebuild mid-build.
            WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(ShakeTip.offer()));
          }
          return FutureBuilder<bool>(
            future: year == null ? Future.value(false) : rewindEnough(year),
            builder: (context, enough) {
              final pages = homeCardPages(
                  rewind: year != null && enough.data == true,
                  christmas: christmas,
                  order: RewindFlag.homeCardOrder.value,
                  now: DateTime.now(),
                  birthday: Birthday.isToday);
              if (pages.isEmpty) return const SizedBox.shrink();
              final slider = _StickySlider(
                tipLink: christmas ? tipLink : null,
                key: ValueKey(pages.join()),
                pages: [
                  for (final p in pages)
                    switch (p) {
                      HomePage.birthday => const BirthdayPage(),
                      HomePage.rewind => RewindPage(year: year!),
                      HomePage.christmas => const ChristmasPage(),
                    },
                ],
              );
              if (!christmas) {
                return Padding(padding: const EdgeInsets.fromLTRB(14, 8, 14, 6), child: slider);
              }
              return _withLights(slider);
            },
          );
        },
      );
}

/// The same card and anchor as Home, without account checks or feature flags.
Widget shakeTipPreviewCard(LayerLink link) => _withLights(
    _StickySlider(tipLink: link, pages: const [ChristmasPage()]));

Widget _withLights(Widget slider) => Stack(clipBehavior: Clip.none, children: [
      Padding(padding: const EdgeInsets.fromLTRB(14, 26, 14, 6), child: slider),
      const Positioned(left: 0, right: 0, top: 0, height: 46, child: FairyLights()),
    ]);

class _StickySlider extends StatefulWidget {
  const _StickySlider({super.key, required this.pages, required this.tipLink});
  final LayerLink? tipLink;
  final List<Widget> pages;

  @override
  State<_StickySlider> createState() => _StickySliderState();
}

class _StickySliderState extends State<_StickySlider> with SingleTickerProviderStateMixin {
  static const height = 132.0, autoEvery = Duration(seconds: 30);
  late final Ticker _ticker;
  double _pos = 0, _vel = 0, _target = 0, _width = 1;
  bool _dragging = false;
  Duration _prev = Duration.zero;
  Timer? _auto;

  int get _n => widget.pages.length;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    if (_n > 1) _auto = Timer.periodic(autoEvery, (_) => _goTo((_target + 1) % _n));
  }

  @override
  void dispose() {
    _auto?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  void _goTo(double target) {
    _target = target;
    if (!_ticker.isActive) {
      _prev = Duration.zero;
      _ticker.start();
    }
  }

  /// A spring with a little overshoot: the "sticky" snap.
  void _tick(Duration e) {
    final dt = ((e - _prev).inMicroseconds / 1e6).clamp(0.0, 0.032);
    _prev = e;
    if (_dragging) return;
    final a = -260 * (_pos - _target) - 20 * _vel;
    _vel += a * dt;
    _pos += _vel * dt;
    if ((_pos - _target).abs() < .0005 && _vel.abs() < .001) {
      _pos = _target;
      _vel = 0;
      _ticker.stop();
    }
    setState(() {});
  }

  static double _rubber(double x) => .35 * x / (1 + .9 * x);

  @override
  Widget build(BuildContext context) {
    final ledge = SnowLedge(
      child: SizedBox(
        height: height,
        child: LayoutBuilder(builder: (context, box) {
          _width = box.maxWidth;
          // Paint order: stacked-behind pages first, swiped-away ones last.
          final order = List.generate(_n, (i) => i)
            ..sort((a, b) {
              double key(int i) => i - _pos < 0 ? -100.0 + (i - _pos) : (i - _pos);
              return key(b).compareTo(key(a));
            });
          return Stack(clipBehavior: Clip.none, children: [
            for (final i in order) _page(i),
          ]);
        }),
      ),
    );
    final card = widget.tipLink == null
        ? ledge
        : CompositedTransformTarget(link: widget.tipLink!, child: ledge);
    if (_n < 2) return card;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      GestureDetector(
        onHorizontalDragDown: (_) => _auto?.cancel(), // touched: no more auto-slide
        onHorizontalDragStart: (_) => _dragging = true,
        onHorizontalDragUpdate: (d) => setState(() {
          var p = _pos - d.delta.dx / _width;
          final max = (_n - 1).toDouble();
          // Rubber band past the ends (work on the unstretched position).
          if (p < 0) p = -_rubber(-p);
          if (p > max) p = max + _rubber(p - max);
          _pos = p;
        }),
        onHorizontalDragEnd: (d) {
          _dragging = false;
          final flick = -(d.primaryVelocity ?? 0) / _width;
          _vel = flick;
          _goTo((_pos + (flick * .15).clamp(-.5, .5)).roundToDouble().clamp(0, _n - 1));
        },
        child: card,
      ),
      Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < _n; i++)
            () {
              final a = math.max(0.0, 1 - (i - _pos).abs());
              return Container(
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: 6 + 14 * a,
                height: 6,
                decoration: BoxDecoration(
                  color: a > .5 ? const Color(0xFFFF7A29) : Colors.white.withValues(alpha: .25),
                  borderRadius: BorderRadius.circular(3),
                ),
              );
            }(),
        ]),
      ),
    ]);
  }

  Widget _page(int i) {
    final rel = i - _pos;
    final Matrix4 m;
    double dim = 0;
    if (rel >= 0) {
      final r = math.min(rel, 1.0);
      m = Matrix4.identity()
        ..translateByDouble(rel * 18.0, 0.0, 0, 1)
        ..translateByDouble(_width / 2, height, 0, 1)
        ..scaleByDouble(1 - .06 * rel, 1 - .06 * rel, 1, 1)
        ..translateByDouble(-_width / 2, -height, 0, 1);
      dim = .35 * r;
    } else {
      m = Matrix4.identity()
        ..translateByDouble(rel * _width * 1.08, 0.0, 0, 1)
        ..translateByDouble(_width / 2, height, 0, 1)
        ..rotateZ(rel * 5 * math.pi / 180)
        ..scaleByDouble(1 + .02 * rel, 1 + .02 * rel, 1, 1)
        ..translateByDouble(-_width / 2, -height, 0, 1);
    }
    return Positioned.fill(
      child: Transform(
        transform: m,
        child: IgnorePointer(
          ignoring: rel.abs() > .5, // only the front page takes taps
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              boxShadow: const [BoxShadow(color: Color(0x77000000), blurRadius: 24, offset: Offset(0, 10))],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Stack(fit: StackFit.expand, children: [
                widget.pages[i],
                if (dim > 0) IgnorePointer(child: ColoredBox(color: Colors.black.withValues(alpha: dim))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
