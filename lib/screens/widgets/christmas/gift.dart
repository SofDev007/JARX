// Gift a song (Christmas, admin switch "Christmas"): the song menu's "Gift
// this song" wraps it with a note (POST /gift) and shares the link; opening
// a gift link (<server>/g/<id> or jarx://gift/<id>) shows a wrapped box that
// unwraps with a little snow and plays the song.

import 'dart:convert';
import 'dart:math' as math;

import 'package:Bloomee/core/models/exported.dart';
import 'package:Bloomee/core/models/media_playlist_model.dart';
import 'package:Bloomee/routes/app_router.dart';
import 'package:Bloomee/screens/widgets/snackbar.dart';
import 'package:Bloomee/services/account/account.dart';
import 'package:Bloomee/services/audio_service_initializer.dart';
import 'package:Bloomee/services/plugin_cache_codec.dart' show trackFromJson, trackToJson;
import 'package:Bloomee/utils/load_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

/// The gift id in a gift link, or null.
String? giftIdIn(String text) =>
    RegExp(r'(?:/g/|jarx://gift/)([A-Za-z0-9]{10})\b').firstMatch(text)?[1];

const _red = Color(0xFFD62839), _gold = Color(0xFFFFC83C), _ink = Color(0xFF131113);

/// "Gift this song": a note, then the link goes out through the share sheet.
Future<void> showGiftSheet(BuildContext context, Track track) async {
  final note = TextEditingController(text: 'Merry Christmas! This one is for you. 🎄');
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF1B1320),
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) {
      var sending = false;
      return StatefulBuilder(
        // Clear of the keyboard AND of Android's navigation bar (the button
        // sat under the nav bar on the realme 5 Pro), scrolling if short.
        builder: (ctx, setState) => SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              20,
              18,
              20,
              20 +
                  math.max(MediaQuery.viewInsetsOf(ctx).bottom,
                      MediaQuery.viewPaddingOf(ctx).bottom)),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Gift this song 🎁', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            const Text('It arrives wrapped. They tap to unwrap it.', style: TextStyle(color: Colors.white60, fontSize: 13)),
            const SizedBox(height: 14),
            Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(width: 48, height: 48, child: LoadImageCached(imageUrl: track.thumbnail.url)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('${track.title}\n${track.artists.map((a) => a.name).take(2).join(', ')}',
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white)),
              ),
            ]),
            const SizedBox(height: 14),
            TextField(
              controller: note,
              maxLength: 140,
              maxLines: 2,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Note',
                labelStyle: const TextStyle(color: Colors.white60),
                filled: true,
                fillColor: Colors.white.withValues(alpha: .06),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _red, padding: const EdgeInsets.symmetric(vertical: 14)),
                onPressed: sending
                    ? null
                    : () async {
                        setState(() => sending = true);
                        final link = await _wrap(track, note.text);
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        if (link == null) return;
                        await SharePlus.instance.share(ShareParams(
                            text: '🎁 I sent you a song on JARX. Tap to unwrap it: $link', subject: 'A song for you'));
                      },
                icon: const Icon(Icons.card_giftcard_rounded),
                label: Text(sending ? 'Wrapping…' : 'Wrap it & send', style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
          ]),
        ),
      );
    },
  );
  note.dispose();
}

Future<String?> _wrap(Track track, String note) async {
  try {
    final res = await Account.instance.api('POST', '/gift',
        body: {'track': trackToJson(track)..remove('lyrics'), 'note': note.trim()});
    if (res?.statusCode == 200) return (jsonDecode(res!.body) as Map)['link'] as String;
    SnackbarService.showMessage(res?.statusCode == 429
        ? "That's 20 gifts today. Santa needs a break too. 🎅"
        : "Couldn't wrap it. Check the internet and try again.");
  } catch (_) {
    SnackbarService.showMessage("Couldn't wrap it. Check the internet and try again.");
  }
  return null;
}

/// Opens gift [id]: fetches it, then shows the wrapped box.
Future<void> openGift(String id) async {
  final ctx = AppRouter.globalRouterKey.currentContext;
  if (ctx == null) return;
  SnackbarService.showMessage('Fetching your gift…', loading: true);
  try {
    final res = await Account.instance.api('GET', '/gift/$id');
    SnackbarService.hide();
    if (res?.statusCode != 200) {
      SnackbarService.showMessage(res?.statusCode == 404
          ? 'This gift has expired or the link is wrong.'
          : "Couldn't open the gift. Are you signed in and online?");
      return;
    }
    final g = jsonDecode(res!.body) as Map<String, dynamic>;
    final track = trackFromJson((g['track'] as Map).cast<String, dynamic>());
    if (!ctx.mounted) return;
    await showGeneralDialog<void>(
      context: ctx,
      barrierDismissible: true,
      barrierLabel: 'Gift',
      barrierColor: Colors.black87,
      pageBuilder: (_, __, ___) => _Unwrap(from: '${g['from'] ?? 'Someone'}', note: '${g['note'] ?? ''}', track: track),
    );
  } catch (_) {
    SnackbarService.hide();
    SnackbarService.showMessage("Couldn't open the gift. Are you signed in and online?");
  }
}

class _Unwrap extends StatefulWidget {
  const _Unwrap({required this.from, required this.note, required this.track});
  final String from, note;
  final Track track;
  @override
  State<_Unwrap> createState() => _UnwrapState();
}

class _UnwrapState extends State<_Unwrap> with SingleTickerProviderStateMixin {
  late final _open = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void dispose() {
    _open.dispose();
    super.dispose();
  }

  Future<void> _play() async {
    Navigator.of(context).pop();
    final player = await PlayerInitializer().getBloomeeMusicPlayer();
    await player.loadPlaylist(Playlist(tracks: [widget.track], title: 'Gift from ${widget.from}'),
        idx: 0, doPlay: true);
  }

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: Center(
          child: AnimatedBuilder(
            animation: _open,
            builder: (context, _) {
              final p = _open.value;
              final lid = Curves.easeOutBack.transform((p / .45).clamp(0.0, 1.0));
              final reveal = Curves.easeOut.transform(((p - .35) / .65).clamp(0.0, 1.0));
              return SizedBox(
                width: 320,
                height: 460,
                child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                  if (p > 0) Positioned.fill(child: CustomPaint(painter: _Confetti(p))),
                  // The box: tap it to unwrap.
                  Opacity(
                    opacity: 1 - reveal,
                    child: GestureDetector(
                      onTap: () {
                        if (_open.isAnimating || _open.value > 0) return;
                        HapticFeedback.mediumImpact();
                        _open.forward();
                      },
                      child: SizedBox(
                        width: 220,
                        height: 260,
                        child: CustomPaint(painter: _Box(lid)),
                      ),
                    ),
                  ),
                  if (p == 0)
                    Positioned(
                      bottom: 40,
                      child: Column(children: [
                        Text('${widget.from} sent you a song', style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        const Text('Tap the gift to unwrap it', style: TextStyle(color: Colors.white60)),
                      ]),
                    ),
                  if (reveal > 0)
                    Opacity(
                      opacity: reveal,
                      child: Transform.scale(scale: .85 + .15 * reveal, child: _card()),
                    ),
                ]),
              );
            },
          ),
        ),
      );

  Widget _card() => Container(
        width: 300,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: const Color(0xFF1F1626), borderRadius: BorderRadius.circular(24)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(width: 180, height: 180, child: LoadImageCached(imageUrl: widget.track.thumbnail.url)),
          ),
          const SizedBox(height: 14),
          Text(widget.track.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
          Text(widget.track.artists.map((a) => a.name).take(2).join(', '),
              style: const TextStyle(color: Colors.white60)),
          if (widget.note.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text('"${widget.note}"\n— ${widget.from}',
                textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFFFE3D6), fontStyle: FontStyle.italic)),
          ],
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFF7A29), foregroundColor: _ink),
              onPressed: _play,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Play it', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
          ),
        ]),
      );
}

/// The wrapped box; [lid] 0 closed → 1 flown off.
class _Box extends CustomPainter {
  _Box(this.lid);
  final double lid;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final box = Rect.fromLTWH(w * .1, h * .38, w * .8, h * .6);
    canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(10)), Paint()..color = _red);
    canvas.drawRect(Rect.fromCenter(center: box.center, width: w * .14, height: box.height), Paint()..color = _gold);
    canvas.save();
    canvas.translate(w / 2 + lid * w * .6, h * .34 - lid * h * .9);
    canvas.rotate(lid * .9);
    final top = Rect.fromCenter(center: Offset.zero, width: w * .92, height: h * .14);
    canvas.drawRRect(RRect.fromRectAndRadius(top, const Radius.circular(8)), Paint()..color = const Color(0xFFB81E32));
    canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: w * .14, height: h * .14), Paint()..color = _gold);
    final bow = Paint()
      ..color = _gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * .05;
    canvas.drawOval(Rect.fromCenter(center: Offset(-w * .11, -h * .12), width: w * .22, height: h * .12), bow);
    canvas.drawOval(Rect.fromCenter(center: Offset(w * .11, -h * .12), width: w * .22, height: h * .12), bow);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Box old) => old.lid != lid;
}

/// Snow and confetti bursting out of the box ([p] 0 → 1).
class _Confetti extends CustomPainter {
  _Confetti(this.p);
  final double p;
  static const _colors = [Colors.white, _gold, _red, Color(0xFF50DC78), Color(0xFF5AAAFF)];
  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(12);
    final c = Offset(size.width / 2, size.height * .45);
    for (var i = 0; i < 70; i++) {
      final a = -math.pi / 2 + (r.nextDouble() - .5) * math.pi * 1.3;
      final v = 160 + r.nextDouble() * 220;
      final t = p * 1.4;
      final pos = c + Offset(math.cos(a) * v * t, math.sin(a) * v * t + 260 * t * t);
      final paint = Paint()..color = _colors[i % _colors.length].withValues(alpha: (1 - p).clamp(0.0, 1.0));
      canvas.drawCircle(pos, i % _colors.length == 0 ? 3.5 : 2.6, paint);
    }
  }

  @override
  bool shouldRepaint(_Confetti old) => old.p != p;
}
