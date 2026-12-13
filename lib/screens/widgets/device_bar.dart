// The player's device bar ("THIS PHONE · realme 5 Pro", or the Bluetooth
// headphones' name) and the "Playing on" sheet it opens: this phone's output
// and volume, then the user's other phones with JARX open, to control them
// from here (services/remote_control.dart).

import 'dart:async';
import 'dart:io';

import 'package:Bloomee/core/theme/app_theme.dart';
import 'package:Bloomee/services/account/account.dart';
import 'package:Bloomee/screens/widgets/jam_widgets.dart';
import 'package:Bloomee/screens/widgets/remote_widgets.dart';
import 'package:Bloomee/services/jam.dart';
import 'package:Bloomee/services/remote_control.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Where the sound goes: [kind] is bluetooth, wired, usb or phone.
class AudioOutput {
  const AudioOutput(this.kind, this.name, this.phone);
  final String kind, name, phone;

  static const _channel = MethodChannel('jarx/app');

  static Future<AudioOutput> now() async {
    if (!Platform.isAndroid) {
      return const AudioOutput('phone', 'This device', 'This device');
    }
    try {
      final m = await _channel.invokeMapMethod<String, String>('audioOutput');
      return AudioOutput(
          m?['kind'] ?? 'phone', m?['name'] ?? 'This phone', m?['phone'] ?? '');
    } catch (_) {
      return const AudioOutput('phone', 'This phone', '');
    }
  }

  bool get onPhone => kind == 'phone';

  IconData get icon => switch (kind) {
        'bluetooth' => Icons.bluetooth_audio_rounded,
        'wired' || 'usb' => Icons.headphones_rounded,
        _ => Icons.speaker_rounded,
      };

  @override
  bool operator ==(Object o) =>
      o is AudioOutput && o.kind == kind && o.name == name && o.phone == phone;

  @override
  int get hashCode => Object.hash(kind, name, phone);
}

/// Bottom of the player: the speaker icon and where the music plays.
class DeviceBar extends StatefulWidget {
  const DeviceBar({super.key});

  @override
  State<DeviceBar> createState() => _DeviceBarState();
}

class _DeviceBarState extends State<DeviceBar> with WidgetsBindingObserver {
  AudioOutput? _out;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    // ponytail: polls every 3 s while the player is open; an Android
    // AudioDeviceCallback would push changes if this ever costs too much.
    _poll = Timer.periodic(const Duration(seconds: 3), (_) => _refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _refresh() async {
    final out = await AudioOutput.now();
    if (mounted && out != _out) setState(() => _out = out);
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<List<JamMember>>(
          valueListenable: JamSession.instance.members,
          builder: (context, members, _) => _bar(context, members));

  Widget _bar(BuildContext context, List<JamMember> members) {
    final out = _out;
    // In a Jam: who's listening, instead of this phone's speaker.
    final inJam = JamSession.instance.code.value != null;
    final label = inJam
        ? 'IN A JAM'
        : out == null
            ? ''
            : out.onPhone
                ? 'THIS PHONE'
                : out.name.toUpperCase();
    final sub = inJam
        ? members.map((m) => m.name).join(' + ')
        : out == null
            ? ''
            : out.onPhone
                ? out.name
                : out.phone;
    return Semantics(
      button: true,
      label: 'Playing on $label. Show devices',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          await showDevicesSheet(context);
          _refresh();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Row(children: [
            Icon(out?.icon ?? Icons.speaker_rounded,
                color: Default_Theme.accentColor2, size: 20),
            const SizedBox(width: 8),
            // Fills the bar: the devices icon sits at the right edge.
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: label,
                      style: const TextStyle(
                          color: Default_Theme.accentColor2,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6)),
                  if (sub.isNotEmpty)
                    TextSpan(
                        text: '  ·  $sub',
                        style: TextStyle(
                            color: Default_Theme.primaryColor2
                                .withValues(alpha: 0.55),
                            fontSize: 11.5)),
                ]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.devices_rounded,
                size: 20,
                color: Default_Theme.primaryColor1.withValues(alpha: 0.8)),
          ]),
        ),
      ),
    );
  }
}

/// "Playing on": where this phone's sound goes and its volume, then the
/// user's other phones with JARX open (remote_widgets.dart).
Future<void> showDevicesSheet(BuildContext context) async {
  RemoteControl.instance.wake();
  final out = await AudioOutput.now();
  final vol = await MediaVolume.get() ?? 0;
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF1B1022),
    showDragHandle: true,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    // Above the keyboard while typing a Jam code (it used to cover the box).
    builder: (context) => Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxHeight: (MediaQuery.sizeOf(context).height -
                    MediaQuery.viewInsetsOf(context).bottom) *
                0.85),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Playing on',
                  style: TextStyle(
                      color: Default_Theme.primaryColor1,
                      fontSize: 20,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              _NowCard(out, vol),
              // Listen together (a Jam).
              const JamCard(),
              const _Section('YOUR OTHER PHONES'),
              const _OtherPhones(),
            ],
          ),
        ),
      ),
    ),
    ),
  );
}

class _NowCard extends StatelessWidget {
  const _NowCard(this.out, this.vol);
  final AudioOutput out;
  final int vol;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Default_Theme.accentColor2.withValues(alpha: 0.12),
          border: Border.all(
              color: Default_Theme.accentColor2.withValues(alpha: 0.45)),
        ),
        child: Column(children: [
          Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: Default_Theme.accentColor2.withValues(alpha: 0.2),
            ),
            child: Icon(out.onPhone ? Icons.smartphone_rounded : out.icon,
                color: Default_Theme.accentColor2),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(out.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Default_Theme.primaryColor1,
                        fontSize: 15,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                    switch (out.kind) {
                      'bluetooth' => 'Bluetooth · on ${out.phone}',
                      'wired' => 'Headphones · on ${out.phone}',
                      'usb' => 'USB · on ${out.phone}',
                      _ => 'This phone · speaker',
                    },
                    style: const TextStyle(
                        color: Default_Theme.accentColor2, fontSize: 12)),
              ],
            ),
          ),
          const Icon(Icons.graphic_eq_rounded,
              color: Default_Theme.accentColor2),
        ]),
          const SizedBox(height: 10),
          // This phone's media volume (the same as its volume buttons).
          VolumeSlider(percent: vol, onDone: MediaVolume.set),
        ]),
      );
}

class _Section extends StatelessWidget {
  const _Section(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 6),
        child: Text(label,
            style: TextStyle(
                color: Default_Theme.primaryColor2.withValues(alpha: 0.55),
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1)),
      );
}

class _Row extends StatelessWidget {
  const _Row(
      {required this.icon,
      required this.title,
      required this.sub});
  final IconData icon;
  final String title, sub;

  @override
  Widget build(BuildContext context) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: Colors.white.withValues(alpha: 0.06),
              ),
              child: Icon(icon, color: Default_Theme.primaryColor1, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          color: Default_Theme.primaryColor1,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                  Text(sub,
                      style: TextStyle(
                          color:
                              Default_Theme.primaryColor2.withValues(alpha: 0.6),
                          fontSize: 12)),
                ],
              ),
            ),
          ]),
      );
}

/// The other phones signed in to this account that have JARX open.
class _OtherPhones extends StatelessWidget {
  const _OtherPhones();

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<List<RemoteDevice>>(
        valueListenable: RemoteControl.instance.devices,
        builder: (context, phones, _) {
          if (phones.isEmpty) {
            return _Row(
              icon: Icons.devices_other_rounded,
              title: 'No other phone right now',
              sub: Account.instance.signedIn
                  ? 'Open JARX on another phone signed in to your account '
                      'and it shows here, so you can control its music'
                  : 'Sign in to control JARX on your other phones',
            );
          }
          return Column(children: [for (final d in phones) RemotePhoneCard(d)]);
        },
      );
}
