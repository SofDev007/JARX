// "Arnav Jaiswal" signing itself on the About page: one pen writes each
// letter along its centre line at one steady speed, the ink showing behind
// the pen tip. It writes when it scrolls into view; tap (or click) to sign
// again. Reduced motion: shown finished.
// Letters and strokes: see signature_data.dart.

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:Bloomee/screens/widgets/signature_data.dart';
import 'package:Bloomee/services/db/dao/settings_dao.dart';
import 'package:Bloomee/services/db/db_provider.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Parses the SVG path subset the signature uses (M m L l Q q Z z).
Path parseSigPath(String d) {
  final toks = RegExp(r'[MmLlQqZz]|-?(?:\d+\.?\d*|\.\d+)')
      .allMatches(d)
      .map((m) => m[0]!)
      .toList();
  final path = Path();
  var i = 0;
  var cmd = 'M';
  double x = 0, y = 0, sx = 0, sy = 0;
  double n() => double.parse(toks[i++]);
  while (i < toks.length) {
    final t = toks[i];
    if (RegExp(r'^[A-Za-z]$').hasMatch(t)) {
      cmd = t;
      i++;
      if (cmd == 'z' || cmd == 'Z') {
        path.close();
        x = sx;
        y = sy;
        continue;
      }
    }
    switch (cmd) {
      case 'M':
        x = n();
        y = n();
        path.moveTo(x, y);
        (sx, sy, cmd) = (x, y, 'L');
      case 'm':
        x += n();
        y += n();
        path.moveTo(x, y);
        (sx, sy, cmd) = (x, y, 'l');
      case 'L':
        x = n();
        y = n();
        path.lineTo(x, y);
      case 'l':
        x += n();
        y += n();
        path.lineTo(x, y);
      case 'Q':
        final cx = n(), cy = n();
        x = n();
        y = n();
        path.quadraticBezierTo(cx, cy, x, y);
      case 'q':
        final cx = x + n(), cy = y + n();
        x += n();
        y += n();
        path.quadraticBezierTo(cx, cy, x, y);
      default:
        i++; // unknown token: skip
    }
  }
  return path;
}

class _Stroke {
  _Stroke(this.width, this.length, this.path, this.at)
      : metrics = path.computeMetrics().toList();
  final double width, length, at;
  final Path path;
  final List<ui.PathMetric> metrics;
}

class _Letter {
  _Letter(this.x, this.outline, this.strokes);
  final double x;
  final Path outline;
  final List<_Stroke> strokes;
  double get end => strokes.isEmpty ? 0 : strokes.last.at + strokes.last.length;
}

/// The laid-out signature: letters, their strokes, the ink box (em units).
class SigLayout {
  SigLayout(String text) {
    var x = 0.0, run = 0.0;
    double l = double.infinity, t = double.infinity;
    double r = -double.infinity, b = -double.infinity;
    final chars = text.split('');
    for (var i = 0; i < chars.length; i++) {
      final ch = chars[i];
      final g = sigGlyphs[ch];
      if (g == null) continue;
      final (adv, d, x1, y1, x2, y2) = g;
      if (d != null) {
        final strokes = [
          for (final (w, len, sd) in sigStrokes[ch] ?? const <(double, double, String)>[])
            _Stroke(w, len, parseSigPath(sd), (run += len) - len),
        ];
        letters.add(_Letter(x, parseSigPath('M$x 0$d'), strokes));
        l = math.min(l, x + x1);
        r = math.max(r, x + x2);
        t = math.min(t, y1);
        b = math.max(b, y2);
      }
      x += adv + (sigKern[ch + (i + 1 < chars.length ? chars[i + 1] : '')] ?? 0);
    }
    total = math.max(1, run);
    const pad = 400 * 0.22 * 0.5; // half the widest pen stroke
    box = letters.isEmpty
        ? Rect.zero
        : Rect.fromLTRB(l - pad, t - pad, r + pad, b + pad);
  }

  final letters = <_Letter>[];
  late final double total;
  late final Rect box;
}

class _SigPainter extends CustomPainter {
  _SigPainter(this.sig, this.progress, this.ink, this.tip)
      : super(repaint: progress);
  final SigLayout sig;
  final Animation<double> progress;
  final Color ink, tip;

  @override
  void paint(Canvas canvas, Size size) {
    final box = sig.box;
    if (box.isEmpty) return;
    final s = math.min(size.width / box.width, size.height / box.height);
    canvas.save();
    canvas.translate((size.width - box.width * s) / 2 - box.left * s,
        (size.height - box.height * s) / 2 - box.top * s);
    canvas.scale(s);
    final head = progress.value * sig.total;
    Offset? pen;

    void letters(Paint fill) {
      for (final l in sig.letters) {
        if (head >= l.end) {
          canvas.drawPath(l.outline, fill);
          continue;
        }
        if (head <= (l.strokes.isEmpty ? 0 : l.strokes.first.at)) continue;
        // Ink only where the pen has been: strokes as a mask over the letter.
        canvas.saveLayer(box, Paint());
        canvas.save();
        canvas.translate(l.x, 0);
        for (final st in l.strokes) {
          final f = ((head - st.at) / st.length).clamp(0.0, 1.0);
          if (f <= 0) break;
          final mask = Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = st.width
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round;
          for (final m in st.metrics) {
            canvas.drawPath(m.extractPath(0, m.length * f), mask);
            if (f < 1) {
              final tan = m.getTangentForOffset(m.length * f);
              if (tan != null) pen = tan.position + Offset(l.x, 0);
            }
          }
        }
        canvas.restore();
        canvas.drawPath(l.outline, Paint.from(fill)..blendMode = BlendMode.srcIn);
        canvas.restore();
      }
    }

    // A soft glow under the ink, then the ink.
    canvas.saveLayer(
        box,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(sigmaX: 7, sigmaY: 7)
          ..colorFilter = ColorFilter.mode(
              ink.withValues(alpha: 0.45), BlendMode.srcIn));
    letters(Paint()..color = ink);
    canvas.restore();
    letters(Paint()..color = ink);

    final p = pen;
    if (p != null && progress.value < 1) {
      canvas.drawCircle(
          p,
          60,
          Paint()
            ..color = tip.withValues(alpha: 0.75)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26));
      canvas.drawCircle(p, 15, Paint()..color = const Color(0xFFFFF3E6));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SigPainter old) => old.sig != sig || old.ink != ink;
}

class DevSignature extends StatefulWidget {
  const DevSignature({super.key, this.height = 118});
  final double height;

  static const name = 'Arnav Jaiswal';
  static const hintKey = 'about_sign_again_hint';

  @override
  State<DevSignature> createState() => _DevSignatureState();
}

class _DevSignatureState extends State<DevSignature>
    with SingleTickerProviderStateMixin {
  static final _sig = SigLayout(DevSignature.name);
  late final _anim = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 3000));
  ScrollPosition? _scroll;
  bool _started = false, _hint = false;
  Timer? _hintTimer;

  @override
  void initState() {
    super.initState();
    _anim.addStatusListener((s) {
      if (s == AnimationStatus.completed) _maybeHint();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scroll?.removeListener(_check);
    _scroll = Scrollable.maybeOf(context)?.position;
    _scroll?.addListener(_check);
  }

  bool get _reduce => MediaQuery.disableAnimationsOf(context);

  /// Starts writing once most of it is on screen.
  void _check() {
    if (_started || !mounted) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final screen = MediaQuery.sizeOf(context).height;
    if (top + box.size.height * 0.6 > screen || top + box.size.height * 0.4 < 0) {
      return;
    }
    _started = true;
    _scroll?.removeListener(_check);
    if (_reduce) {
      _anim.value = 1;
    } else {
      _anim.forward(from: 0);
    }
  }

  Future<void> _maybeHint() async {
    if (_hint || !mounted) return;
    final settings = SettingsDAO(DBProvider.db);
    if (await settings.getSettingBool(DevSignature.hintKey) == true) return;
    await settings.putSettingBool(DevSignature.hintKey, true);
    if (!mounted) return;
    setState(() => _hint = true);
    _hintTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _hint = false);
    });
  }

  void _replay() {
    if (_reduce) return;
    HapticFeedback.selectionClick();
    _anim.forward(from: 0);
  }

  @override
  void dispose() {
    _scroll?.removeListener(_check);
    _hintTimer?.cancel();
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Semantics(
        button: true,
        label: '${DevSignature.name}, signature. Tap to sign again.',
        excludeSemantics: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _replay,
            child: SizedBox(
              height: widget.height,
              width: double.infinity,
              child: CustomPaint(
                painter: _SigPainter(_sig, _anim, const Color(0xFFF4EADB),
                    const Color(0xFFFEBD88)),
              ),
            ),
          ),
        ),
      ),
      const Text('DEVELOPER · JARX',
          style: TextStyle(
              color: Color(0xFFC3B9CF),
              fontSize: 11.5,
              letterSpacing: 3,
              fontFamily: 'Gilroy')),
      AnimatedOpacity(
        opacity: _hint ? 1 : 0,
        duration: const Duration(milliseconds: 400),
        child: Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          ),
          child: Text(
              defaultTargetPlatform == TargetPlatform.windows ||
                      defaultTargetPlatform == TargetPlatform.macOS ||
                      defaultTargetPlatform == TargetPlatform.linux
                  ? '✍ Click to sign again'
                  : '✍ Tap to sign again',
              style: const TextStyle(
                  color: Color(0xA0FFFFFF), fontSize: 12, fontFamily: 'Gilroy')),
        ),
      ),
    ]);
  }
}

/// The signature's letters and code come with their licences.
void registerSignatureLicences() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Mrs Saint Delafield (font outlines)'],
        await rootBundle.loadString('assets/licenses/OFL-MrsSaintDelafield.txt'));
    yield LicenseEntryWithLineBreaks(['Signature (Componentry)'],
        await rootBundle.loadString('assets/licenses/MIT-Componentry-Signature.txt'));
  });
}
