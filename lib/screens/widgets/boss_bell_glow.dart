// The bell while a message from the owner is unseen (owner, 14 Dec 2026):
// a yellow ring that breathes (glows brighter and softer) and a small shake
// every few seconds, to catch the eye. With "remove animations" on the
// phone, the ring just stays lit.

import 'dart:math' as math;

import 'package:flutter/material.dart';

const bossYellow = Color(0xFFFFC83D);

class BossBellGlow extends StatefulWidget {
  const BossBellGlow({super.key, required this.child, this.on = true});
  final Widget child;
  final bool on;

  @override
  State<BossBellGlow> createState() => _BossBellGlowState();
}

/// The shake: still for most of the 4 s, then a few shrinking swings.
double bellSwing(double t) {
  const start = .82;
  if (t < start) return 0;
  final k = (t - start) / (1 - start);
  return math.sin(k * math.pi * 6) * .35 * (1 - k);
}

class _BossBellGlowState extends State<BossBellGlow> with TickerProviderStateMixin {
  late final AnimationController _breath;
  late final AnimationController _shake;

  @override
  void initState() {
    super.initState();
    _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));
    _shake = AnimationController(vsync: this, duration: const Duration(seconds: 4));
  }

  void _sync(bool still) {
    if (widget.on && !still) {
      if (!_breath.isAnimating) _breath.repeat(reverse: true);
      if (!_shake.isAnimating) _shake.repeat();
    } else {
      _breath.stop();
      _shake.stop();
      _breath.value = 1;
      _shake.value = 0;
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.on) {
      _sync(true);
      return widget.child;
    }
    _sync(MediaQuery.of(context).disableAnimations);
    return AnimatedBuilder(
      animation: Listenable.merge([_breath, _shake]),
      builder: (context, child) {
        final b = Curves.easeInOut.transform(_breath.value);
        return Transform.rotate(
          angle: bellSwing(_shake.value),
          alignment: Alignment.topCenter,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: bossYellow.withValues(alpha: .55 + .45 * b), width: 2),
              boxShadow: [
                BoxShadow(
                  color: bossYellow.withValues(alpha: .25 + .45 * b),
                  blurRadius: 8 + 14 * b,
                  spreadRadius: 1 + 3 * b,
                ),
              ],
            ),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}
