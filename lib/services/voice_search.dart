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

/// What she said in Latin letters, or null (cancelled, or nothing heard).
/// Indian English writes Hindi words the way YouTube Music titles do
/// ("mere sapno ki rani"); anything still in Devanagari is romanized.
Future<String?> listenForSong(BuildContext context) async {
  String? words;
  try {
    words = await _app.invokeMethod<String>(
        'listen', {'lang': 'en-IN', 'prompt': 'Say a song name, mummy'});
  } catch (_) {}
  if (words == _cancelled) return null;
  if (usableWords(words)) return romanize(words!.trim());
  if (!context.mounted) return null;
  final w = await _whisper(context);
  return w == null ? null : romanize(w);
}

const _vowels = {
  'अ': 'a',
  'आ': 'a',
  'इ': 'i',
  'ई': 'i',
  'उ': 'u',
  'ऊ': 'u',
  'ऋ': 'ri',
  'ए': 'e',
  'ऐ': 'ai',
  'ओ': 'o',
  'औ': 'au',
  'ऑ': 'o',
  'ऍ': 'e',
};
const _matras = {
  'ा': 'a',
  'ि': 'i',
  'ी': 'i',
  'ु': 'u',
  'ू': 'u',
  'ृ': 'ri',
  'े': 'e',
  'ै': 'ai',
  'ो': 'o',
  'ौ': 'au',
  'ॉ': 'o',
  'ॅ': 'e',
};
const _consonants = {
  'क': 'k',
  'ख': 'kh',
  'ग': 'g',
  'घ': 'gh',
  'ङ': 'n',
  'च': 'ch',
  'छ': 'chh',
  'ज': 'j',
  'झ': 'jh',
  'ञ': 'n',
  'ट': 't',
  'ठ': 'th',
  'ड': 'd',
  'ढ': 'dh',
  'ण': 'n',
  'त': 't',
  'थ': 'th',
  'द': 'd',
  'ध': 'dh',
  'न': 'n',
  'प': 'p',
  'फ': 'ph',
  'ब': 'b',
  'भ': 'bh',
  'म': 'm',
  'य': 'y',
  'र': 'r',
  'ल': 'l',
  'व': 'v',
  'श': 'sh',
  'ष': 'sh',
  'स': 's',
  'ह': 'h',
  'क़': 'q',
  'ख़': 'kh',
  'ग़': 'g',
  'ज़': 'z',
  'ड़': 'r',
  'ढ़': 'rh',
  'फ़': 'f',
};
const _nukta = {
  'क': 'q',
  'ख': 'kh',
  'ग': 'g',
  'ज': 'z',
  'ड': 'r',
  'ढ': 'rh',
  'फ': 'f'
};

/// Devanagari in the Latin letters people type song names with
/// ("मेरे सपनों की रानी" -> "mere sapnon ki rani"); other text is kept.
// ponytail: rough Hinglish spelling (the word-final and "-CaCa-" schwa
// dropped), enough for YouTube Music's fuzzy search.
String romanize(String s) {
  if (!RegExp(r'[\u0900-\u097F]').hasMatch(s)) return s;
  final c = s.split('');
  final out = StringBuffer();
  for (var i = 0; i < c.length; i++) {
    final ch = c[i];
    var cons = _consonants[ch];
    if (cons != null) {
      if (i + 1 < c.length && c[i + 1] == '़') {
        cons = _nukta[ch] ?? cons;
        i++;
      }
      out.write(cons);
      final next = i + 1 < c.length ? c[i + 1] : '';
      if (_matras.containsKey(next) || next == '्') continue;
      // Inherent "a": not at a word's end, nor before a consonant that has
      // its own vowel after a vowel ("sapnon", not "sapanon").
      final atEnd = next.isEmpty || !_isDeva(next);
      final after = i + 2 < c.length ? c[i + 2] : '';
      final drop = atEnd ||
          (_consonants.containsKey(next) &&
              (_matras.containsKey(after) ||
                  !_isDeva(after) ||
                  after.isEmpty) &&
              _hadVowelBefore(c, i));
      if (!drop) out.write('a');
    } else if (_matras[ch] != null) {
      out.write(_matras[ch]);
    } else if (_vowels[ch] != null) {
      out.write(_vowels[ch]);
    } else if (ch == 'ं' || ch == 'ँ') {
      out.write('n');
    } else if (ch == 'ः') {
      out.write('h');
    } else if (ch == '्' || ch == '़') {
    } else if (ch == '।' || ch == '॥') {
      out.write(' ');
    } else if (ch.codeUnitAt(0) >= 0x0966 && ch.codeUnitAt(0) <= 0x096F) {
      out.write(ch.codeUnitAt(0) - 0x0966);
    } else {
      out.write(ch);
    }
  }
  return out.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

bool _isDeva(String ch) =>
    ch.isNotEmpty && ch.codeUnitAt(0) >= 0x0900 && ch.codeUnitAt(0) <= 0x097F;

/// Whether the consonant at [i] follows a written or inherent vowel in its
/// word (so it isn't the word's first letter).
bool _hadVowelBefore(List<String> c, int i) =>
    i > 0 && _isDeva(c[i - 1]) && !'ंँ्'.contains(c[i - 1]);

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
      final res =
          await Account.instance.api('POST', '/ai/transcribe', body: bytes);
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
                      stops: [
                        0,
                        0.55,
                        1
                      ]),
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
                  style:
                      const TextStyle(fontSize: 17, color: Color(0xFF9C8F9E))),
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
