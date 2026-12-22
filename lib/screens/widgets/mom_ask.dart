// MOM edition, item 9 (owner's wording, 22 Dec 2026): removing a song from
// the queue asks in plain words, with big Yes / No buttons, instead of an
// Undo snackbar. Yes removes it, No keeps it.

import 'package:Bloomee/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

Future<bool> askRemoveFromList(BuildContext context, String title) async {
  Widget button(BuildContext c, String label, bool value, Color bg) => Expanded(
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          onPressed: () => Navigator.pop(c, value),
          child: Text(label,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        ),
      );
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: const Color(0xFF1E1520),
      title: const Text('Mummy, remove this song from the list?',
          style: TextStyle(color: Default_Theme.primaryColor1, fontSize: 20)),
      content: Text(title,
          style: TextStyle(
              color: Default_Theme.primaryColor1.withValues(alpha: 0.7),
              fontSize: 16)),
      actions: [
        Row(children: [
          button(c, 'No', false, const Color(0xFF2F2333)),
          const SizedBox(width: 12),
          button(c, 'Yes', true, Default_Theme.accentColor2),
        ]),
      ],
    ),
  );
  return yes ?? false;
}
