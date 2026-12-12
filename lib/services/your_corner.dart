// "Your corner" (tap your photo on Home): this month's listening, top 5
// artists and songs, and a silly comparison of the minutes.

import 'package:Bloomee/services/player/listening_time.dart';

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June', 'July', //
  'August', 'September', 'October', 'November', 'December',
];

/// The month Your corner shows: this one, except in its first 3 days when
/// last month has something (on the 1st there's almost nothing yet).
({String label, ListeningStats stats}) cornerMonth(
    ListeningStats all, DateTime now) {
  final last = DateTime(now.year, now.month - 1);
  final lastStats = all.months[monthKey(last)];
  if (now.day <= 3 && lastStats != null && lastStats.totalMs > 0) {
    return (label: _monthNames[last.month - 1], stats: lastStats);
  }
  return (
    label: _monthNames[now.month - 1],
    stats: all.months[monthKey(now)] ?? ListeningStats(now, 0, {}),
  );
}

/// (what, minutes one of it takes, sentence with {n})
const _comparisons = [
  ('Titanic', 195, "That's {n} Titanic movie{s}, back to back."),
  ('Sholay', 204, 'Enough to watch Sholay {n} times.'),
  ('3 Idiots', 170, 'Enough to watch 3 Idiots {n} times.'),
  ('DDLJ', 189, 'Enough to watch DDLJ {n} times.'),
  ('HAHK', 206, 'Enough to watch Hum Aapke Hain Koun..! {n} times.'),
  ('Wasseypur', 160, 'Enough to watch Gangs of Wasseypur {n} times.'),
  ('Baahubali', 158, 'Enough to watch Baahubali {n} times.'),
  ('Lagaan', 224, 'Enough to watch Lagaan {n} times, back to back.'),
  ('Harry Potter', 1180, 'Enough to watch all 8 Harry Potter films {n} times.'),
  ('Maggi', 2, 'That’s {n} packet{s} of 2-minute Maggi.'),
  ('Chai', 5, "That's {n} cup{s} of chai, brewed one after another."),
  ('Cooker', 10, 'Enough for {n} round{s} of 3 pressure-cooker whistles.'),
  ('IPL', 210, 'Longer than {n} full IPL match{es}.'),
  ('ODI', 480, 'Longer than {n} full one-day match{es}.'),
  ('Test', 1800, 'Longer than {n} full 5-day Test match{es}.'),
  ('Flight', 130, 'You could fly Mumbai to Delhi {n} times.'),
  ('Rajdhani', 960, 'You could ride the Rajdhani Express from Mumbai to Delhi {n} times.'),
  ('Charging', 90, 'Your phone could charge from 0 to 100 {n} times.'),
  ('Exam', 180,
      'You could sit {n} board exam paper{s}, 3 hours each. Without the stress.'),
  ('Sunlight', 8.3, 'Sunlight could travel from the Sun to Earth {n} times.'),
  ('ISS', 92,
      'The International Space Station circled Earth {n} times meanwhile.'),
  ('Wedding', 4320, 'That’s {n} three-day Indian wedding{s}, non-stop.'),
  ('Mahabharat', 4230, 'Enough to watch the whole Mahabharat serial {n} times.'),
  ('Chandrayaan', 57600,
      'Chandrayaan-3 took 40 days from launch to the Moon. You did that {n} times.'),
];

/// A silly comparison of [minutes], or null when there's too little to
/// compare. Whole numbers only, and only ones from 1 to 999 (no
/// "0 Mahabharats", no "40000 kettles"); which one changes with [day].
String? sillyComparison(int minutes, int day) {
  final fits = [
    for (final c in _comparisons)
      if (minutes / c.$2 >= 1 && (minutes / c.$2).round() <= 999)
        (c.$3, (minutes / c.$2).round()),
  ];
  if (fits.isEmpty) return null;
  final (text, n) = fits[day % fits.length];
  final one = n == 1;
  return text
      .replaceAll('{n} times', one ? 'once' : '$n times')
      .replaceAll('{n}', '$n')
      .replaceAll('{s}', one ? '' : 's')
      .replaceAll('{es}', one ? '' : 'es');
}

/// "1 h 05 min" / "42 min".
String minutesText(int ms) {
  final m = ms ~/ 60000;
  if (m < 60) return '$m min';
  return '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')} min';
}
