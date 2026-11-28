// Jam screens (services/jam.dart): the "Start a Jam" card in "Playing on",
// the Jam sheet that springs up (who's in, the link with Copy / Send, the QR
// to scan, the camera to scan a friend's), and the "JAM · 2 listening" chip
// that replaces "Enjoying from" in the player.

import 'dart:async';

import 'package:Bloomee/core/theme/app_theme.dart';
import 'package:Bloomee/screens/widgets/snackbar.dart';
import 'package:Bloomee/services/jam.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr/qr.dart';
import 'package:share_plus/share_plus.dart';

const _pink = Default_Theme.accentColor2;
const _blue = Default_Theme.accentColor1light;
const _txt = Default_Theme.primaryColor1;
Color get _muted => Default_Theme.primaryColor2.withValues(alpha: 0.6);

/// Starts a Jam (if not in one) and opens the Jam sheet.
Future<void> openJam(BuildContext context) async {
  final jam = JamSession.instance;
  HapticFeedback.mediumImpact();
  if (jam.code.value == null) {
    // Started while the sheet springs up; it fills in when ready.
    unawaited(jam.start().then((err) {
      if (err != null) SnackbarService.showMessage(err);
    }));
  }
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close Jam',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 380),
    pageBuilder: (_, __, ___) => const Align(
        alignment: Alignment.bottomCenter, child: _JamSheet()),
    // Springs up from the bottom right (where the Jam button is), with a
    // small bounce.
    transitionBuilder: (_, a, __, child) => FadeTransition(
      opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
      child: ScaleTransition(
        alignment: const Alignment(0.6, 1),
        scale: Tween(begin: 0.6, end: 1.0)
            .animate(CurvedAnimation(parent: a, curve: Curves.easeOutBack)),
        child: child,
      ),
    ),
  );
}

/// Fades and slides [child] in after [delayMs] (the link, then the QR).
class _Arrive extends StatefulWidget {
  const _Arrive({required this.delayMs, required this.child});
  final int delayMs;
  final Widget child;

  @override
  State<_Arrive> createState() => _ArriveState();
}

class _ArriveState extends State<_Arrive> {
  bool _in = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: widget.delayMs), () {
      if (mounted) setState(() => _in = true);
    });
  }

  @override
  Widget build(BuildContext context) => AnimatedSlide(
        offset: _in ? Offset.zero : const Offset(0, 0.15),
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
            opacity: _in ? 1 : 0,
            duration: const Duration(milliseconds: 320),
            child: widget.child),
      );
}

class _JamSheet extends StatelessWidget {
  const _JamSheet();

  @override
  Widget build(BuildContext context) {
    final jam = JamSession.instance;
    return Material(
      color: const Color(0xFF1B1022),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
          child: ValueListenableBuilder<String?>(
            valueListenable: jam.code,
            builder: (context, code, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                          color: const Color(0xFF5A4A62),
                          borderRadius: BorderRadius.circular(2))),
                ),
                const SizedBox(height: 12),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Jam',
                              style: TextStyle(
                                  color: _txt,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w700)),
                          Text('Listen together · up to 8 phones',
                              style: TextStyle(color: _muted, fontSize: 12.5)),
                        ]),
                  ),
                  // Scan a friend's Jam code.
                  _Square(
                    icon: Icons.photo_camera_rounded,
                    tooltip: "Scan a friend's Jam code",
                    onTap: () {
                      Navigator.pop(context);
                      jam.scan();
                    },
                  ),
                ]),
                const SizedBox(height: 14),
                const _Members(),
                if (code == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 60),
                    child: Center(
                        child: CircularProgressIndicator(color: _pink)),
                  )
                else ...[
                  _Arrive(
                    delayMs: 120,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _section('SHARE THE LINK'),
                          _LinkPill(jam.link),
                        ]),
                  ),
                  _Arrive(
                    delayMs: 260,
                    child: Column(children: [
                      _section('OR LET THEM SCAN', center: true),
                      _QrCode(jam.link),
                    ]),
                  ),
                  const _JamQueue(),
                ],
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                          foregroundColor: _txt,
                          side: const BorderSide(color: Color(0xFF4A3D52)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12))),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFFF6B6B),
                          side: BorderSide(
                              color: const Color(0xFFFF4D4D)
                                  .withValues(alpha: 0.6),
                              width: 1.5),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12))),
                      onPressed: code == null
                          ? null
                          : () {
                              Navigator.pop(context);
                              jam.leave();
                            },
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: ValueListenableBuilder<List<JamMember>>(
                        valueListenable: jam.members,
                        builder: (context, _, __) => Text(
                            jam.iStarted ? 'End Jam' : 'Leave Jam',
                            style:
                                const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ),
                ]),
                ValueListenableBuilder<List<JamMember>>(
                  valueListenable: jam.members,
                  builder: (context, _, __) => !jam.iStarted || code == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                              'You started it: ending it stops it for everyone',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: _muted, fontSize: 11)),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _section(String t, {bool center = false}) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(t,
            textAlign: center ? TextAlign.center : TextAlign.start,
            style: TextStyle(
                color: _txt.withValues(alpha: 0.55),
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1)),
      );
}

/// Who's in: initials, then "You · waiting for friends…" or the names.
class _Members extends StatelessWidget {
  const _Members();

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<List<JamMember>>(
        valueListenable: JamSession.instance.members,
        builder: (context, members, _) {
          final others = members.length - 1;
          return Row(children: [
            for (final (i, m) in members.take(5).indexed)
              Transform.translate(
                offset: Offset(-8.0 * i, 0),
                child: _Avatar(m.name, i),
              ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                others <= 0
                    ? 'You · waiting for friends…'
                    : members.map((m) => m.name).join(', '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: _muted, fontSize: 12.5),
              ),
            ),
          ]);
        },
      );
}

class _Avatar extends StatelessWidget {
  const _Avatar(this.name, this.i);
  final String name;
  final int i;

  static const _colors = [
    [Color(0xFF7B3DF0), _pink],
    [Color(0xFFFFB347), _pink],
    [Color(0xFF0EA5E0), _blue],
    [Color(0xFF3DDC84), Color(0xFF0EA5E0)],
  ];

  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFF1B1022), width: 2),
          gradient: LinearGradient(colors: _colors[i % _colors.length]),
        ),
        child: Text(name.isEmpty ? '?' : name[0].toUpperCase(),
            style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w800)),
      );
}

/// The link, with Copy and Send next to it (and only here).
class _LinkPill extends StatelessWidget {
  const _LinkPill(this.link);
  final String link;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          border: Border.all(color: const Color(0xFF4A3D52)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(children: [
          Expanded(
            child: Text(link.replaceFirst('https://', ''),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: _blue, fontSize: 12.5, fontFamily: 'monospace')),
          ),
          _Square(
            icon: Icons.copy_rounded,
            tooltip: 'Copy link',
            onTap: () {
              Clipboard.setData(ClipboardData(text: link));
              SnackbarService.showMessage('Link copied');
            },
          ),
          const SizedBox(width: 6),
          _Square(
            icon: Icons.send_rounded,
            tooltip: 'Send link',
            filled: true,
            onTap: () => SharePlus.instance.share(ShareParams(
                text: 'Join my Jam on JARX and listen together: $link')),
          ),
        ]),
      );
}

class _Square extends StatelessWidget {
  const _Square(
      {required this.icon,
      required this.tooltip,
      required this.onTap,
      this.filled = false});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: filled ? _pink : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: SizedBox(
                width: 36,
                height: 36,
                child: Icon(icon, size: 18, color: Colors.white)),
          ),
        ),
      );
}

/// The QR code of [data], drawn here (white card, the JARX "J" in the
/// middle; high error correction keeps it readable under the logo). Only
/// for scanning: no share button.
class _QrCode extends StatelessWidget {
  const _QrCode(this.data);
  final String data;

  @override
  Widget build(BuildContext context) {
    final qr = QrImage(QrCode.fromData(
        data: data, errorCorrectLevel: QrErrorCorrectLevel.H));
    return Container(
      width: 184,
      height: 184,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Stack(alignment: Alignment.center, children: [
        CustomPaint(size: const Size.square(160), painter: _QrPainter(qr)),
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: Colors.white, width: 3),
            gradient: const LinearGradient(colors: [_pink, Color(0xFF7B3DF0)]),
          ),
          child: const Text('J',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w900)),
        ),
      ]),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.qr);
  final QrImage qr;

  @override
  void paint(Canvas canvas, Size size) {
    final n = qr.moduleCount;
    final cell = size.width / n;
    final dark = Paint()..color = const Color(0xFF111111);
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        if (qr.isDark(y, x)) {
          canvas.drawRect(
              Rect.fromLTWH(x * cell, y * cell, cell + 0.3, cell + 0.3), dark);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.qr != qr;
}

/// The Jam Queue in the Jam sheet: what's playing and the next songs
/// (everyone's, with who added them). Tap one to play it for everyone.
class _JamQueue extends StatelessWidget {
  const _JamQueue();

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<Map<String, dynamic>?>(
        valueListenable: JamSession.instance.room,
        builder: (context, s, _) {
          final tracks = (s?['tracks'] as List? ?? const []).cast<Map>();
          final idx = (s?['idx'] as num?)?.toInt() ?? 0;
          if (tracks.isEmpty) return const SizedBox.shrink();
          final shown = tracks.skip(idx).take(6).toList();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _JamSheet._section(
                'JAM QUEUE · ${tracks.length - idx} ${tracks.length - idx == 1 ? 'song' : 'songs'}'),
            for (final (i, t) in shown.indexed)
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: i == 0
                    ? null
                    : () {
                        HapticFeedback.selectionClick();
                        JamSession.instance.playAt(idx + i);
                      },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(children: [
                    SizedBox(
                      width: 22,
                      child: i == 0
                          ? const Icon(Icons.graphic_eq_rounded,
                              color: _pink, size: 17)
                          : Text('$i',
                              style: TextStyle(color: _muted, fontSize: 12)),
                    ),
                    Expanded(
                      child: Text('${t['title']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: i == 0 ? _pink : _txt,
                              fontSize: 13.5,
                              fontWeight:
                                  i == 0 ? FontWeight.w700 : FontWeight.w500)),
                    ),
                    if (t['by'] != null)
                      Text('  added by ${t['by']}',
                          style: TextStyle(color: _muted, fontSize: 11)),
                  ]),
                ),
              ),
          ]);
        },
      );
}

/// In "Playing on", above the other phones: "Start a Jam" (and a box to
/// type a friend's Jam code), or the Jam you're in.
class JamCard extends StatelessWidget {
  const JamCard({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
        valueListenable: JamSession.instance.code,
        builder: (context, code, _) => Column(children: [
          _card(context, code),
          if (code == null) const _CodeBox(),
        ]),
      );

  Widget _card(BuildContext context, String? code) => Container(
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _pink.withValues(alpha: 0.55), width: 1.5),
            gradient: LinearGradient(colors: [
              _pink.withValues(alpha: 0.18),
              _blue.withValues(alpha: 0.12)
            ]),
          ),
          child: Row(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: Colors.white.withValues(alpha: 0.08)),
              child: const Icon(Icons.groups_rounded, color: _txt, size: 20),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: ValueListenableBuilder<List<JamMember>>(
                valueListenable: JamSession.instance.members,
                builder: (context, members, _) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(code == null ? 'Start a Jam' : 'In a Jam',
                          style: const TextStyle(
                              color: _txt,
                              fontSize: 14,
                              fontWeight: FontWeight.w700)),
                      Text(
                          code == null
                              ? 'Listen together · same song on every phone'
                              : '${members.length} listening',
                          style: TextStyle(color: _muted, fontSize: 11.5)),
                    ]),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: _pink,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12))),
              onPressed: () {
                Navigator.pop(context);
                openJam(context);
              },
              child: Text(code == null ? 'Jam' : 'Open',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ]),
        );
}

/// "Have a code?": type a friend's Jam code (or scan it) to join.
class _CodeBox extends StatefulWidget {
  const _CodeBox();

  @override
  State<_CodeBox> createState() => _CodeBoxState();
}

class _CodeBoxState extends State<_CodeBox> {
  final _text = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    if (_busy) return;
    setState(() => _busy = true);
    final err = await JamSession.instance.joinCode(_text.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      SnackbarService.showMessage(err);
    } else {
      // The "waiting to be let in" card takes over.
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _text,
              maxLength: 6,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _join(),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9]')),
              ],
              style: const TextStyle(
                  color: _txt,
                  fontSize: 15,
                  letterSpacing: 3,
                  fontWeight: FontWeight.w700),
              decoration: InputDecoration(
                counterText: '',
                isDense: true,
                hintText: 'Have a code? e.g. K7Q2PX',
                hintStyle: TextStyle(
                    color: _muted, fontSize: 13, letterSpacing: 0.3),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.06),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFF4A3D52))),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: Color(0xFF4A3D52))),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: _blue)),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _busy
              ? const SizedBox(
                  width: 36,
                  height: 36,
                  child: Padding(
                      padding: EdgeInsets.all(8),
                      child: CircularProgressIndicator(
                          strokeWidth: 2.4, color: _pink)))
              : _Square(
                  icon: Icons.login_rounded,
                  tooltip: 'Join',
                  filled: true,
                  onTap: _join),
          const SizedBox(width: 6),
          _Square(
            icon: Icons.photo_camera_rounded,
            tooltip: "Scan a friend's Jam code",
            onTap: () {
              Navigator.pop(context);
              JamSession.instance.scan();
            },
          ),
        ]),
      );
}

/// "JAM · 2 listening" at the top of the player, in place of "Enjoying
/// from", while in a Jam; tap for the Jam sheet. [orElse] otherwise.
class JamChip extends StatelessWidget {
  const JamChip({super.key, required this.orElse});
  final Widget orElse;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String?>(
        valueListenable: JamSession.instance.code,
        builder: (context, code, _) => code == null
            ? orElse
            : ValueListenableBuilder<List<JamMember>>(
                valueListenable: JamSession.instance.members,
                builder: (context, members, _) => InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => openJam(context),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: _pink.withValues(alpha: 0.5)),
                      gradient: LinearGradient(colors: [
                        _pink.withValues(alpha: 0.25),
                        _blue.withValues(alpha: 0.2)
                      ]),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.groups_rounded,
                          color: Colors.white, size: 15),
                      const SizedBox(width: 6),
                      Text('JAM · ${members.length} listening',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
              ),
      );
}
