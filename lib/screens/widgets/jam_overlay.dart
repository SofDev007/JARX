// Jam's moments over any screen (services/jam.dart):
// - joining: "Waiting for Arnav to let you in…" with pulsing rings;
// - let in: "You're in the Jam!" with a check that bounces in and confetti;
// - turned away: a short, kind note;
// - the host: "Didi wants to join your Jam" springs down from the top, with
//   Let in / Not now; let in, it turns into "Didi joined ✓" and slides away.

import 'dart:async';
import 'dart:math' as math;

import 'package:Bloomee/core/theme/app_theme.dart';
import 'package:Bloomee/services/jam.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _pink = Default_Theme.accentColor2;
const _blue = Default_Theme.accentColor1light;
const _txt = Default_Theme.primaryColor1;
const _card = Color(0xFF1B1022);

class JamOverlayHost extends StatefulWidget {
  const JamOverlayHost({super.key, required this.child});
  final Widget child;

  @override
  State<JamOverlayHost> createState() => _JamOverlayHostState();
}

enum _Moment { none, admitted, denied }

class _JamOverlayHostState extends State<JamOverlayHost> {
  final jam = JamSession.instance;
  StreamSubscription<JamEvent>? _sub;
  _Moment _moment = _Moment.none;
  Timer? _clear;

  /// Let in a moment ago: shown as "Didi joined ✓" before sliding away.
  final _joined = <JamMember>[];

  @override
  void initState() {
    super.initState();
    _sub = jam.events.listen((e) {
      if (e is JamAdmitted) _show(_Moment.admitted, 2400);
      if (e is JamDenied) _show(_Moment.denied, 2800);
    });
  }

  void _show(_Moment m, int ms) {
    HapticFeedback.heavyImpact();
    setState(() => _moment = m);
    _clear?.cancel();
    _clear = Timer(Duration(milliseconds: ms), () {
      if (mounted) setState(() => _moment = _Moment.none);
    });
  }

  void _letIn(JamMember m) {
    HapticFeedback.mediumImpact();
    jam.answer(m, letIn: true);
    setState(() => _joined.add(m));
    Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _joined.remove(m));
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _clear?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        // Waiting at the door.
        ValueListenableBuilder<JamStatus>(
          valueListenable: jam.status,
          builder: (context, status, _) => _Fade(
            show: status == JamStatus.waiting && !jam.iStarted,
            child: _Dim(child: _Waiting(host: jam.hostName, code: jam.code.value)),
          ),
        ),
        // Let in / turned away.
        _Fade(
          show: _moment != _Moment.none,
          child: _Dim(
            onTap: () => setState(() => _moment = _Moment.none),
            child: _moment == _Moment.denied
                ? _Denied(host: jam.hostName)
                : const _Admitted(),
          ),
        ),
        // The host: who's at the door.
        Positioned(
          left: 12,
          right: 12,
          top: MediaQuery.paddingOf(context).top + 8,
          child: ValueListenableBuilder<List<JamMember>>(
            valueListenable: jam.requests,
            builder: (context, requests, _) => Column(children: [
              for (final m in _joined)
                _SpringDown(key: ValueKey('j${m.id}'), child: _JoinedCard(m)),
              for (final m in requests)
                _SpringDown(
                  key: ValueKey('r${m.id}'),
                  child: _RequestCard(
                    m,
                    onLetIn: () => _letIn(m),
                    onNotNow: () => jam.answer(m, letIn: false),
                  ),
                ),
            ]),
          ),
        ),
      ]);
}

/// Fades and grows [child] in and out.
class _Fade extends StatelessWidget {
  const _Fade({required this.show, required this.child});
  final bool show;
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        ignoring: !show,
        child: AnimatedOpacity(
          opacity: show ? 1 : 0,
          duration: const Duration(milliseconds: 280),
          child: AnimatedScale(
            scale: show ? 1 : 0.92,
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutBack,
            child: show ? child : const SizedBox.shrink(),
          ),
        ),
      );
}

class _Dim extends StatelessWidget {
  const _Dim({required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          color: Colors.black.withValues(alpha: 0.6),
          alignment: Alignment.center,
          padding: const EdgeInsets.all(28),
          child: child,
        ),
      );
}

Widget _box({required List<Widget> children}) => Material(
      color: _card,
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 20),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );

/// "Waiting for Arnav to let you in…" with rings pulsing out of the avatar.
class _Waiting extends StatefulWidget {
  const _Waiting({required this.host, required this.code});
  final String host;
  final String? code;

  @override
  State<_Waiting> createState() => _WaitingState();
}

class _WaitingState extends State<_Waiting>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1800))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final host = widget.host.isEmpty ? 'the host' : widget.host;
    return _box(children: [
      SizedBox(
        width: 130,
        height: 130,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) =>
              CustomPaint(painter: _RingsPainter(_c.value), child: _avatar(host)),
        ),
      ),
      const SizedBox(height: 14),
      Text('Waiting for $host to let you in…',
          textAlign: TextAlign.center,
          style: const TextStyle(
              color: _txt, fontSize: 17, fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Text('Jam ${widget.code ?? ''}',
          style: TextStyle(
              color: _txt.withValues(alpha: 0.55),
              fontSize: 12.5,
              letterSpacing: 1)),
      const SizedBox(height: 16),
      TextButton(
        onPressed: () => JamSession.instance.leave(quiet: true),
        child: const Text('Cancel', style: TextStyle(color: _blue)),
      ),
    ]);
  }

  static Widget _avatar(String name) => Center(
        child: Container(
          width: 62,
          height: 62,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [Color(0xFF7B3DF0), _pink])),
          child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w800)),
        ),
      );
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    for (var i = 0; i < 3; i++) {
      final p = (t + i / 3) % 1;
      canvas.drawCircle(
          c,
          31 + p * 34,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..color = Color.lerp(_pink, _blue, p)!.withValues(alpha: 1 - p));
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.t != t;
}

/// "You're in the Jam!": a check that bounces in, with confetti.
class _Admitted extends StatefulWidget {
  const _Admitted();

  @override
  State<_Admitted> createState() => _AdmittedState();
}

class _AdmittedState extends State<_Admitted>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1400))
    ..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final members = JamSession.instance.members.value;
    final others = members.where((m) => m.host).map((m) => m.name).join(', ');
    return _box(children: [
      SizedBox(
        width: 150,
        height: 130,
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final pop = Curves.elasticOut.transform((_c.value * 1.6).clamp(0, 1));
            return CustomPaint(
              painter: _ConfettiPainter(_c.value),
              child: Center(
                child: Transform.scale(
                  scale: pop,
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(colors: [_pink, _blue])),
                    child: const Icon(Icons.check_rounded,
                        color: Colors.white, size: 44),
                  ),
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 10),
      const Text("You're in the Jam! 🎉",
          style: TextStyle(
              color: _txt, fontSize: 19, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(
          others.isEmpty
              ? 'Same song, same moment, on every phone'
              : 'Listening with $others',
          textAlign: TextAlign.center,
          style: TextStyle(color: _txt.withValues(alpha: 0.6), fontSize: 13)),
      const SizedBox(height: 6),
    ]);
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t);
  final double t;
  static final _bits = List.generate(26, (i) {
    final r = math.Random(i * 7 + 3);
    return (
      angle: r.nextDouble() * math.pi * 2,
      dist: 45 + r.nextDouble() * 35,
      color: [_pink, _blue, const Color(0xFFFFD23F), const Color(0xFF3DDC84)][i % 4],
      spin: r.nextDouble() * 6,
    );
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final p = Curves.easeOutCubic.transform(t.clamp(0, 1));
    for (final b in _bits) {
      final pos = c +
          Offset(math.cos(b.angle), math.sin(b.angle)) * b.dist * p +
          Offset(0, 18 * t * t);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(b.spin * t);
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              const Rect.fromLTWH(-3, -1.5, 6, 3), const Radius.circular(1)),
          Paint()..color = b.color.withValues(alpha: (1 - t).clamp(0, 1)));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

class _Denied extends StatelessWidget {
  const _Denied({required this.host});
  final String host;

  @override
  Widget build(BuildContext context) => _box(children: [
        const Text('🙈', style: TextStyle(fontSize: 46)),
        const SizedBox(height: 10),
        Text(
            '${host.isEmpty ? 'The host' : host} didn\'t let you in this time',
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: _txt, fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text('Ask them for a new invite',
            style: TextStyle(color: _txt.withValues(alpha: 0.6), fontSize: 13)),
      ]);
}

/// Springs down from the top with a small bounce.
class _SpringDown extends StatelessWidget {
  const _SpringDown({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 650),
        curve: Curves.elasticOut,
        builder: (context, v, child) => Transform.translate(
          offset: Offset(0, -90 * (1 - v)),
          child: Opacity(opacity: v.clamp(0, 1), child: child),
        ),
        child: Padding(padding: const EdgeInsets.only(bottom: 8), child: child),
      );
}

Widget _bannerBox({required Widget child, Color? border}) => Material(
      color: _card,
      elevation: 12,
      shadowColor: _pink.withValues(alpha: 0.4),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(
              color: border ?? _pink.withValues(alpha: 0.55), width: 1.5)),
      child: Padding(padding: const EdgeInsets.all(12), child: child),
    );

class _RequestCard extends StatelessWidget {
  const _RequestCard(this.m, {required this.onLetIn, required this.onNotNow});
  final JamMember m;
  final VoidCallback onLetIn, onNotNow;

  @override
  Widget build(BuildContext context) => _bannerBox(
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [Color(0xFFFFB347), _pink])),
            child: Text(m.name.isEmpty ? '?' : m.name[0].toUpperCase(),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: m.name,
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                const TextSpan(text: ' wants to join your Jam'),
              ]),
              style: const TextStyle(color: _txt, fontSize: 14),
            ),
          ),
          TextButton(
            onPressed: onNotNow,
            child: Text('Not now',
                style: TextStyle(color: _txt.withValues(alpha: 0.65))),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: _pink,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12))),
            onPressed: onLetIn,
            child: const Text('Let in',
                style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]),
      );
}

class _JoinedCard extends StatelessWidget {
  const _JoinedCard(this.m);
  final JamMember m;

  @override
  Widget build(BuildContext context) => _bannerBox(
        border: const Color(0xFF3DDC84),
        child: Row(children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 600),
            curve: Curves.elasticOut,
            builder: (context, v, _) => Transform.scale(
              scale: v,
              child: const CircleAvatar(
                radius: 21,
                backgroundColor: Color(0xFF3DDC84),
                child: Icon(Icons.check_rounded, color: Colors.white),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text('${m.name} joined the Jam',
                style: const TextStyle(
                    color: _txt, fontSize: 14, fontWeight: FontWeight.w700)),
          ),
          const Text('🎉', style: TextStyle(fontSize: 22)),
        ]),
      );
}
