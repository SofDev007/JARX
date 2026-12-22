// MOM edition voice search (option C, owner's pick 22 Dec 2026): the phone's
// own speech recognizer first (MainActivity "listen"); when it hears nothing
// usable, JARX records 6 s itself and the JARX server turns it into words
// with Groq Whisper (POST /ai/transcribe). The words go straight to a
// YouTube Music search.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:Bloomee/core/theme/app_theme.dart';
import 'package:Bloomee/services/account/account.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

const _app = MethodChannel('jarx/app');
const _cancelled = '\u0000cancelled';

/// Usable words: at least two letters (not "", ".", "um").
bool usableWords(String? s) =>
    s != null && RegExp(r'\p{L}.*\p{L}', unicode: true).hasMatch(s.trim());

/// What she said, or null (cancelled, or nothing heard).
Future<String?> listenForSong(BuildContext context) async {
  String? words;
  try {
    words = await _app.invokeMethod<String>(
        'listen', {'lang': 'hi-IN', 'prompt': 'Say a song name, mummy'});
  } catch (_) {}
  if (words == _cancelled) return null;
  if (usableWords(words)) return words!.trim();
  if (!context.mounted) return null;
  return _whisper(context);
}

/// Records up to 6 s (Stop ends it sooner) and asks the server.
Future<String?> _whisper(BuildContext context) async {
  if (!await Permission.microphone.request().isGranted) return null;
  if (!context.mounted) return null;
  final hint = ValueNotifier('Listening, mummy… say a song name');
  final done = Completer<bool>(); // true: Stop / time up, false: Cancel
  final ok = await _app.invokeMethod<bool>('recordStart') ?? false;
  if (!ok) return null;
  if (!context.mounted) {
    await _app.invokeMethod<String>('recordStop');
    return null;
  }
  final timer = Timer(const Duration(seconds: 6), () {
    if (!done.isCompleted) done.complete(true);
  });
  String? text;
  final sheet = showDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: const Color(0xF20A040C),
    builder: (c) => _VoiceOverlay(
        hint: hint,
        onStop: () {
          if (!done.isCompleted) done.complete(true);
        },
        onCancel: () {
          if (!done.isCompleted) done.complete(false);
        }),
  );
  final use = await done.future;
  timer.cancel();
  final path = await _app.invokeMethod<String>('recordStop');
  if (use && path != null) {
    hint.value = 'Searching on YouTube Music…';
    try {
      final bytes = await File(path).readAsBytes();
      final res = await Account.instance
          .api('POST', '/ai/transcribe', body: bytes);
      if (res != null && res.statusCode == 200) {
        final t = '${(jsonDecode(res.body) as Map)['text'] ?? ''}'.trim();
        if (usableWords(t)) text = t;
      }
      File(path).delete().ignore();
    } catch (_) {}
  }
  if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  await sheet;
  hint.dispose();
  if (use && text == null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text("Sorry mummy, I couldn't hear it. Try again?")));
  }
  return text;
}

/// The pink orb from the approved preview.
class _VoiceOverlay extends StatelessWidget {
  const _VoiceOverlay(
      {required this.hint, required this.onStop, required this.onCancel});
  final ValueNotifier<String> hint;
  final VoidCallback onStop, onCancel;

  @override
  Widget build(BuildContext context) {
    const text2 = Color(0xFFF2E7F0);
    return Material(
      color: Colors.transparent,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: onStop,
              child: Container(
                width: 140,
                height: 140,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                      center: Alignment(-0.3, -0.4),
                      colors: [
                        Color(0xFFFF7D98),
                        Default_Theme.accentColor2,
                        Color(0xFFA3123A)
                      ],
                      stops: [0, 0.55, 1]),
                  boxShadow: [
                    BoxShadow(color: Color(0x88FE385E), blurRadius: 40)
                  ],
                ),
                child: const Icon(Icons.mic_rounded,
                    size: 58, color: Colors.white),
              ),
            ),
            const SizedBox(height: 20),
            ValueListenableBuilder<String>(
              valueListenable: hint,
              builder: (_, h, __) => Text(h,
                  style: const TextStyle(fontSize: 17, color: Color(0xFF9C8F9E))),
            ),
            const SizedBox(height: 30),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: text2,
                backgroundColor: const Color(0xFF1A111B),
                side: const BorderSide(color: Color(0xFF3A2B3F)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 40, vertical: 14),
                shape: const StadiumBorder(),
              ),
              onPressed: onCancel,
              child: const Text('Cancel', style: TextStyle(fontSize: 17)),
            ),
          ],
        ),
      ),
    );
  }
}
