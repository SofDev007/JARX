// The candy-cane shake tip (owner's pick A, 13 Dec 2026; preview
// jarx-releases/mockups/home-card-63/shake-tip.html). It FLOATS over Home
// just under the Home card (nothing is pushed down) and lives inside Home's
// own screen, so it can never show on another screen. Tip 1 first; after a
// single shake tip 2. Gone after a storm, ✕, or 8 s.

import 'dart:async';
import 'dart:math' as math;

import 'package:Bloomee/screens/widgets/snowfall.dart' show ShakeTip;
import 'package:flutter/material.dart';

const shakeTips = {
  1: (
    'Shake your phone twice to make it snow',
    'Go on, give it a good shake ❄'
  ),
  2: (
    'Want more snow? Shake your phone',
    'Two quick shakes and watch it pile up'
  ),
};

const _cream = Color(0xFFFFF4EA),
    _red = Color(0xFFD62839),
    _wine = Color(0xFF5B0E1C);

/// Put in a Stack over Home's scroll view.
class ShakeTipLayer extends StatefulWidget {
  const ShakeTipLayer({super.key, required this.link, this.previewStage});
  final LayerLink link;
  final ValueNotifier<int>? previewStage;

  @override
  State<ShakeTipLayer> createState() => _ShakeTipLayerState();
}

class _ShakeTipLayerState extends State<ShakeTipLayer>
    with TickerProviderStateMixin {
  ValueNotifier<int> get _stage => widget.previewStage ?? ShakeTip.stage;
  late final AnimationController _pop = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 500));
  late final AnimationController _wiggle = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600));
  Timer? _hide;
  int _showing = 0;

  @override
  void initState() {
    super.initState();
    _stage.addListener(_onStage);
    _onStage();
  }

  void _onStage() {
    final s = _stage.value;
    _hide?.cancel();
    if (s == 0) {
      if (_showing == 0) return;
      _pop.reverse().then((_) {
        _wiggle.stop();
        setState(() => _showing = 0);
      });
      return;
    }
    _wiggle.repeat();
    setState(() => _showing = s);
    _pop.forward(from: 0);
    _hide = Timer(const Duration(seconds: 8), () => _stage.value = 0);
  }

  @override
  void dispose() {
    _stage.removeListener(_onStage);
    _hide?.cancel();
    _pop.dispose();
    _wiggle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tip = shakeTips[_showing];
    if (tip == null) return const SizedBox.shrink();
    // Follow the card in the same paint frame, even while scrolling.
    return Positioned.fill(
        child: Align(
            alignment: Alignment.topCenter,
            child: CompositedTransformFollower(
                link: widget.link,
                showWhenUnlinked: false,
                targetAnchor: Alignment.bottomCenter,
                followerAnchor: Alignment.topCenter,
                offset: const Offset(0, 10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: AnimatedBuilder(
                    animation: _pop,
                    builder: (context, child) {
                      final v = _pop.value;
                      if (v == 0) return const SizedBox.shrink();
                      final e = Curves.easeOutBack.transform(v);
                      return Opacity(
                        opacity: v.clamp(0, 1),
                        child: Transform.translate(
                          offset: Offset(0, 14 * (1 - e)),
                          child:
                              Transform.scale(scale: .9 + .1 * e, child: child),
                        ),
                      );
                    },
                    child: _Bubble(
                      title: tip.$1,
                      line: tip.$2,
                      wiggle: _wiggle,
                      onClose: () => _stage.value = 0,
                    ),
                  ),
                ))));
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble(
      {required this.title,
      required this.line,
      required this.wiggle,
      required this.onClose});
  final String title, line;
  final Animation<double> wiggle;
  final VoidCallback onClose;

  /// The phone icon's wiggle: still, then a few shrinking shakes.
  static double angle(double t) {
    if (t < .55) return 0;
    final k = (t - .55) / .45;
    return math.sin(k * math.pi * 6) * .32 * (1 - k);
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: const _CandyCaneBorder(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                  color: _red, borderRadius: BorderRadius.circular(14)),
              child: AnimatedBuilder(
                animation: wiggle,
                builder: (_, child) =>
                    Transform.rotate(angle: angle(wiggle.value), child: child),
                child: const Icon(Icons.vibration_rounded,
                    color: Colors.white, size: 26),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            color: _wine,
                            fontWeight: FontWeight.w800,
                            fontSize: 15.5,
                            height: 1.25)),
                    const SizedBox(height: 2),
                    Text(line,
                        style: TextStyle(
                            color: _wine.withValues(alpha: .85),
                            fontSize: 12.5)),
                  ]),
            ),
            IconButton(
              onPressed: onClose,
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.close_rounded,
                  color: _wine.withValues(alpha: .6), size: 20),
            ),
          ]),
        ),
      );
}

/// Cream bubble with a red/white striped edge and a small arrow up to the card.
class _CandyCaneBorder extends CustomPainter {
  const _CandyCaneBorder();

  @override
  void paint(Canvas canvas, Size size) {
    const r = 18.0, edge = 2.5;
    final body =
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(r));
    final arrow = Path()
      ..moveTo(40, 1)
      ..lineTo(50, -9)
      ..lineTo(60, 1)
      ..close();
    final shape = Path()
      ..addRRect(body)
      ..addPath(arrow, Offset.zero);
    canvas.drawShadow(shape, Colors.black, 10, false);
    // Stripes: 45° red bands under the cream, showing only at the edge.
    canvas.save();
    canvas.clipPath(shape);
    canvas.drawRect(const Offset(0, -10) & Size(size.width, size.height + 10),
        Paint()..color = Colors.white);
    final red = Paint()..color = _red;
    for (var x = -size.height - 10; x < size.width + 10; x += 16) {
      canvas.drawPath(
          Path()
            ..moveTo(x, size.height)
            ..lineTo(x + 8, size.height)
            ..lineTo(x + 8 + size.height + 10, -10)
            ..lineTo(x + size.height + 10, -10)
            ..close(),
          red);
    }
    canvas.restore();
    canvas.drawRRect(body.deflate(edge), Paint()..color = _cream);
    canvas.drawPath(
        Path()
          ..moveTo(42.5, edge + 1)
          ..lineTo(50, -9 + edge * 1.6)
          ..lineTo(57.5, edge + 1)
          ..close(),
        Paint()..color = _cream);
  }

  @override
  bool shouldRepaint(_CandyCaneBorder old) => false;
}
