// Remote control screens (services/remote_control.dart): another phone's
// card in the "Playing on" sheet, the player while controlling another
// phone ("control mode"), and the blue mini player of control mode.

import 'dart:async';

import 'package:Bloomee/core/theme/app_theme.dart';
import 'package:Bloomee/services/remote_control.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _blue = Default_Theme.accentColor1light;
const _pink = Default_Theme.accentColor2;
const _txt = Default_Theme.primaryColor1;
Color get _muted => Default_Theme.primaryColor2.withValues(alpha: 0.6);

String _clock(Duration d) {
  final s = d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Rebuilds once a second, so a playing song's progress moves.
class _Ticker extends StatefulWidget {
  const _Ticker({required this.builder});
  final WidgetBuilder builder;

  @override
  State<_Ticker> createState() => _TickerState();
}

class _TickerState extends State<_Ticker> {
  late final Timer _t =
      Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

/// Builds with the latest state of the phone [id] (nothing once it left).
class _Live extends StatelessWidget {
  const _Live({required this.id, required this.builder});
  final String id;
  final Widget Function(BuildContext, RemoteDevice) builder;

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<List<RemoteDevice>>(
        valueListenable: RemoteControl.instance.devices,
        builder: (context, list, _) {
          for (final d in list) {
            if (d.id == id) return builder(context, d);
          }
          return const SizedBox.shrink();
        },
      );
}

class _Cover extends StatelessWidget {
  const _Cover(this.url, {this.size = 40, this.radius = 9});
  final String url;
  final double size, radius;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(
          width: size,
          height: size,
          child: url.isEmpty
              ? Container(
                  decoration: const BoxDecoration(
                      gradient: LinearGradient(
                          colors: [Color(0xFF7B3DF0), _blue])),
                  child: Icon(Icons.music_note_rounded,
                      color: Colors.white70, size: size * 0.45))
              : CachedNetworkImage(imageUrl: url, fit: BoxFit.cover),
        ),
      );
}

/// The song's progress; dragging it seeks the song on that phone.
class _Progress extends StatefulWidget {
  const _Progress(this.d);
  final RemoteDevice d;

  @override
  State<_Progress> createState() => _ProgressState();
}

class _ProgressState extends State<_Progress> {
  double? _drag;

  @override
  Widget build(BuildContext context) => _Ticker(builder: (context) {
        final d = widget.d;
        final dur = d.duration.inMilliseconds.toDouble();
        final pos = d.position.inMilliseconds.toDouble();
        final v = _drag ?? (dur > 0 ? (pos / dur).clamp(0.0, 1.0) : 0.0);
        return Column(children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: SliderComponentShape.noOverlay,
                activeTrackColor: Colors.white,
                inactiveTrackColor: Colors.white24,
                thumbColor: Colors.white),
            child: Slider(
              value: v,
              onChanged: dur > 0 ? (x) => setState(() => _drag = x) : null,
              onChangeEnd: (x) {
                setState(() => _drag = null);
                RemoteControl.instance
                    .send(d, 'seek', {'pos': (x * dur).round()});
              },
            ),
          ),
          const SizedBox(height: 4),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(_clock(Duration(milliseconds: (v * dur).round())),
                style: TextStyle(color: _muted, fontSize: 11)),
            Text(_clock(d.duration),
                style: TextStyle(color: _muted, fontSize: 11)),
          ]),
        ]);
      });
}

/// ⏮ ⏯ ⏭ for that phone.
class _Buttons extends StatelessWidget {
  const _Buttons(this.d, {this.big = false});
  final RemoteDevice d;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final rc = RemoteControl.instance;
    Widget icon(IconData i, String tip, VoidCallback f) => IconButton(
          tooltip: tip,
          iconSize: big ? 34 : 26,
          color: Colors.white,
          icon: Icon(i),
          onPressed: () {
            HapticFeedback.selectionClick();
            f();
          },
        );
    final size = big ? 64.0 : 42.0;
    return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
      icon(Icons.skip_previous_rounded, 'Previous', () => rc.send(d, 'prev')),
      SizedBox(width: big ? 24 : 12),
      InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          HapticFeedback.selectionClick();
          rc.send(d, d.playing ? 'pause' : 'play');
        },
        child: Container(
          width: size,
          height: size,
          decoration:
              const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
          child: Icon(d.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: Colors.black87, size: size * 0.55),
        ),
      ),
      SizedBox(width: big ? 24 : 12),
      icon(Icons.skip_next_rounded, 'Next', () => rc.send(d, 'next')),
    ]);
  }
}

/// A media volume slider; [onDone] gets the new percent when the finger
/// lifts.
class VolumeSlider extends StatefulWidget {
  const VolumeSlider({super.key, required this.percent, required this.onDone});
  final int percent;
  final ValueChanged<int> onDone;

  @override
  State<VolumeSlider> createState() => _VolumeSliderState();
}

class _VolumeSliderState extends State<VolumeSlider> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final v = _drag ?? widget.percent.clamp(0, 100).toDouble();
    return Row(children: [
      Icon(v == 0 ? Icons.volume_off_rounded : Icons.volume_down_rounded,
          size: 19, color: _txt.withValues(alpha: 0.75)),
      Expanded(
        child: SliderTheme(
          data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: SliderComponentShape.noOverlay,
              activeTrackColor: _pink,
              inactiveTrackColor: Colors.white24,
              thumbColor: Colors.white),
          child: Slider(
            value: v,
            max: 100,
            onChanged: (x) => setState(() => _drag = x),
            onChangeEnd: (x) {
              widget.onDone(x.round());
              // Keep showing it until the phone reports the new volume.
              Future.delayed(const Duration(seconds: 3), () {
                if (mounted) setState(() => _drag = null);
              });
            },
          ),
        ),
      ),
      SizedBox(
          width: 38,
          child: Text('${v.round()}%',
              textAlign: TextAlign.right,
              style: TextStyle(color: _muted, fontSize: 11.5))),
    ]);
  }
}

Future<void> _rename(BuildContext context, RemoteDevice d) async {
  final ctrl = TextEditingController(text: d.name);
  final name = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: const Color(0xFF22182A),
      title: const Text('Name this phone',
          style: TextStyle(color: _txt, fontSize: 18)),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLength: 30,
        style: const TextStyle(color: _txt),
        decoration: InputDecoration(
            hintText: d.model,
            hintStyle: TextStyle(color: _muted),
            helperText: 'Leave empty to use ${d.model}',
            helperStyle: TextStyle(color: _muted)),
        onSubmitted: (v) => Navigator.pop(c, v),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        TextButton(
            onPressed: () => Navigator.pop(c, ctrl.text),
            child: const Text('Save')),
      ],
    ),
  );
  if (name != null) RemoteControl.instance.rename(d, name);
}

/// Another phone in the "Playing on" sheet: its name (tap to rename), its
/// song with live progress and controls, its volume, "Move music here" and
/// "Control".
class RemotePhoneCard extends StatelessWidget {
  const RemotePhoneCard(this.d, {super.key});
  final RemoteDevice d;

  @override
  Widget build(BuildContext context) {
    final rc = RemoteControl.instance;
    final hasSong = d.title.isNotEmpty;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF4A3D52), width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _rename(context, d),
          child: Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  color: Colors.white.withValues(alpha: 0.06)),
              child: const Icon(Icons.smartphone_rounded, color: _txt, size: 19),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(d.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: _txt,
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                  ),
                  const SizedBox(width: 5),
                  Icon(Icons.edit_rounded, size: 13, color: _muted),
                ]),
                Row(children: [
                  if (d.model != d.name)
                    Text('${d.model}  ',
                        style: TextStyle(color: _muted, fontSize: 11.5)),
                  Container(
                      width: 7,
                      height: 7,
                      decoration: const BoxDecoration(
                          color: Color(0xFF3DDC84), shape: BoxShape.circle)),
                  Text(' online',
                      style: TextStyle(color: _muted, fontSize: 11.5)),
                ]),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        if (!hasSong)
          Text('Nothing playing', style: TextStyle(color: _muted, fontSize: 12.5))
        else ...[
          Row(children: [
            _Cover(d.art),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: _txt, fontSize: 13.5, fontWeight: FontWeight.w600)),
                Text(d.playing ? d.artist : 'Paused · ${d.artist}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _muted, fontSize: 11.5)),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          _Progress(d),
          _Buttons(d),
        ],
        const SizedBox(height: 6),
        VolumeSlider(
            percent: d.vol, onDone: (v) => rc.send(d, 'volume', {'vol': v})),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                  foregroundColor: _txt,
                  side: const BorderSide(color: Color(0xFF4A3D52)),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12))),
              onPressed: hasSong
                  ? () {
                      rc.moveHere(d);
                      Navigator.pop(context);
                    }
                  : null,
              child: const Text('Move music here',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ValueListenableBuilder<String?>(
              valueListenable: rc.target,
              builder: (context, t, _) => FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: t == d.id ? _blue : _pink,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12))),
                onPressed: () {
                  if (t == d.id) {
                    rc.stopControlling();
                  } else {
                    rc.control(d);
                    Navigator.pop(context);
                    openRemotePlayer(context);
                  }
                },
                child: Text(t == d.id ? 'Stop controlling' : 'Control ▸',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ]),
      ]),
    );
  }
}

void openRemotePlayer(BuildContext context) => Navigator.of(context,
        rootNavigator: true)
    .push(MaterialPageRoute(builder: (_) => const RemotePlayerScreen()));

/// The player in control mode: the other phone's song and controls. This
/// phone is silent.
class RemotePlayerScreen extends StatelessWidget {
  const RemotePlayerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final rc = RemoteControl.instance;
    return ValueListenableBuilder<String?>(
      valueListenable: rc.target,
      builder: (context, id, _) {
        if (id == null) {
          // Control mode ended (stopped, or the phone went offline).
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) Navigator.of(context).maybePop();
          });
          return const Scaffold(backgroundColor: Default_Theme.themeColor);
        }
        return Scaffold(
          backgroundColor: Default_Theme.themeColor,
          body: SafeArea(
            child: _Live(
              id: id,
              builder: (context, d) => Padding(
                padding: const EdgeInsets.fromLTRB(22, 8, 22, 16),
                child: Column(children: [
                  Row(children: [
                    IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.keyboard_arrow_down_rounded,
                            color: _txt, size: 30)),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                            color: _blue.withValues(alpha: 0.12),
                            border: Border.all(
                                color: _blue.withValues(alpha: 0.45)),
                            borderRadius: BorderRadius.circular(12)),
                        child: Row(children: [
                          const Icon(Icons.cast_rounded, color: _blue, size: 17),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text.rich(
                                TextSpan(children: [
                                  const TextSpan(text: 'Controlling '),
                                  TextSpan(
                                      text: d.name,
                                      style: const TextStyle(
                                          color: _blue,
                                          fontWeight: FontWeight.w700)),
                                  const TextSpan(text: ' · this phone is silent'),
                                ]),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: _txt, fontSize: 12)),
                          ),
                        ]),
                      ),
                    ),
                  ]),
                  const Spacer(),
                  _Cover(d.art,
                      size: MediaQuery.sizeOf(context).width * 0.72,
                      radius: 18),
                  const Spacer(),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d.title.isEmpty ? 'Nothing playing' : d.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: _txt,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700)),
                          Text(d.artist,
                              style: TextStyle(color: _muted, fontSize: 14)),
                        ]),
                  ),
                  const SizedBox(height: 14),
                  _Progress(d),
                  const SizedBox(height: 8),
                  _Buttons(d, big: true),
                  const SizedBox(height: 14),
                  VolumeSlider(
                      percent: d.vol,
                      onDone: (v) => rc.send(d, 'volume', {'vol': v})),
                  const SizedBox(height: 16),
                  InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      rc.stopControlling();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 11),
                      decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                              color: _blue.withValues(alpha: 0.6), width: 1.5)),
                      child: Row(children: [
                        const Icon(Icons.cast_rounded, color: _blue, size: 18),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text('PLAYING ON ${d.name.toUpperCase()}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: _blue,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: .5)),
                        ),
                        Text('Back to this phone',
                            style: TextStyle(color: _muted, fontSize: 11.5)),
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The mini player in control mode (blue): the other phone's song.
class RemoteMiniPlayer extends StatelessWidget {
  const RemoteMiniPlayer(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) => _Live(
        id: id,
        builder: (context, d) => GestureDetector(
          onTap: () => openRemotePlayer(context),
          child: Container(
            height: 66,
            margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: const LinearGradient(
                  colors: [Color(0xFF123642), Color(0xFF1D2A3A)]),
              border: Border.all(color: _blue.withValues(alpha: 0.55), width: 1.5),
            ),
            child: Row(children: [
              _Cover(d.art, size: 42),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.title.isEmpty ? 'Nothing playing' : d.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: _txt,
                              fontSize: 14,
                              fontWeight: FontWeight.w600)),
                      Row(children: [
                        const Icon(Icons.cast_rounded, color: _blue, size: 13),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text('Playing on ${d.name}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: _blue,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600)),
                        ),
                      ]),
                    ]),
              ),
              IconButton(
                onPressed: () =>
                    RemoteControl.instance.send(d, d.playing ? 'pause' : 'play'),
                icon: Icon(
                    d.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: Colors.white),
              ),
            ]),
          ),
        ),
      );
}
