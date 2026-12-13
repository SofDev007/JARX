// "When's your birthday?": the date wheels (first-run page, Home sheet,
// Settings › Account). Saved on the account by Birthday.save.

import 'package:Bloomee/core/theme/app_theme.dart';
import 'package:Bloomee/services/birthday/birthday.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

/// Day / month / year wheels in JARX's colours.
class BirthdayWheels extends StatelessWidget {
  const BirthdayWheels({super.key, required this.initial, required this.onChanged});
  final DateTime initial;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    return SizedBox(
      height: 190,
      child: CupertinoTheme(
        data: const CupertinoThemeData(
          brightness: Brightness.dark,
          textTheme: CupertinoTextThemeData(
            dateTimePickerTextStyle:
                TextStyle(color: Default_Theme.primaryColor1, fontSize: 21),
          ),
        ),
        child: CupertinoDatePicker(
          mode: CupertinoDatePickerMode.date,
          dateOrder: DatePickerDateOrder.dmy,
          initialDateTime: initial,
          minimumDate: DateTime(1920),
          maximumDate: DateTime(now.year, now.month, now.day),
          onDateTimeChanged: onChanged,
        ),
      ),
    );
  }
}

/// Where the wheels start when nothing is saved yet.
DateTime birthdayWheelStart() => DateTime(DateTime.now().year - 20, 1, 1);

/// Shows the sheet; true when a birthday was saved (or removed).
Future<bool> showBirthdaySheet(BuildContext context, {bool fromHome = false}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Default_Theme.themeColor,
    shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (_) => _BirthdaySheet(fromHome: fromHome),
  );
  // Closing the Home sheet any way counts as asked.
  if (fromHome && saved != true) await Birthday.markAsked();
  return saved == true;
}

class _BirthdaySheet extends StatefulWidget {
  const _BirthdaySheet({required this.fromHome});
  final bool fromHome;

  @override
  State<_BirthdaySheet> createState() => _BirthdaySheetState();
}

class _BirthdaySheetState extends State<_BirthdaySheet> {
  late DateTime _picked = Birthday.date.value ?? birthdayWheelStart();
  bool _busy = false;
  String? _error;

  Future<void> _save(DateTime? b) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await Birthday.save(b);
    if (!mounted) return;
    if (err == null) return Navigator.pop(context, true);
    setState(() {
      _busy = false;
      _error = err;
    });
  }

  @override
  Widget build(BuildContext context) {
    const fg = Default_Theme.primaryColor1;
    final has = Birthday.date.value != null;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 14, 24, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
                color: fg.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(height: 18),
          const Text('🎂', style: TextStyle(fontSize: 40)),
          const SizedBox(height: 8),
          const Text("When's your birthday?",
              style: TextStyle(color: fg, fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text('JARX will wish you on the day.',
              style: TextStyle(color: fg.withValues(alpha: 0.7), fontSize: 15)),
          const SizedBox(height: 14),
          BirthdayWheels(initial: _picked, onChanged: (d) => _picked = d),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: const TextStyle(color: Colors.redAccent)),
            ),
          const SizedBox(height: 16),
          Row(children: [
            TextButton(
              onPressed: _busy
                  ? null
                  : has
                      ? () => _save(null)
                      : () => Navigator.pop(context, false),
              child: Text(has ? 'Remove' : 'Not now',
                  style: TextStyle(color: fg.withValues(alpha: 0.7), fontSize: 15)),
            ),
            const Spacer(),
            FilledButton(
              onPressed: _busy ? null : () => _save(_picked),
              style: FilledButton.styleFrom(
                backgroundColor: Default_Theme.accentColor2,
                minimumSize: const Size(140, 50),
                shape: const StadiumBorder(),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 20, height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Save', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ]),
        ]),
      ),
    );
  }
}
