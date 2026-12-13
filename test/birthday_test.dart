import 'package:Bloomee/screens/widgets/christmas/home_card.dart';
import 'package:Bloomee/services/account/account.dart';
import 'package:Bloomee/services/birthday/birthday.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a birthday is a real day written YYYY-MM-DD', () {
    expect(parseBirthday('2003-08-15'), DateTime(2003, 8, 15));
    expect(parseBirthday('2004-02-29'), DateTime(2004, 2, 29));
    for (final bad in ['', null, '2001-02-29', '2001-13-01', '15-08-2003', '2003-8-15']) {
      expect(parseBirthday(bad), isNull, reason: '$bad');
    }
    expect(birthdayString(DateTime(2003, 8, 5)), '2003-08-05');
    expect(birthdayLabel(DateTime(2003, 8, 5)), '5 August', reason: 'day and month only');
  });

  test('the wish comes on the day; 29 Feb on 28 Feb in other years', () {
    final b = DateTime(2003, 8, 15);
    expect(isBirthdayOn(b, DateTime(2027, 8, 15, 0, 0)), isTrue);
    expect(isBirthdayOn(b, DateTime(2027, 8, 15, 23, 59)), isTrue);
    expect(isBirthdayOn(b, DateTime(2027, 8, 14, 23, 59)), isFalse);
    expect(isBirthdayOn(b, DateTime(2027, 8, 16)), isFalse);
    final leap = DateTime(2004, 2, 29);
    expect(isBirthdayOn(leap, DateTime(2027, 2, 28)), isTrue);
    expect(isBirthdayOn(leap, DateTime(2028, 2, 28)), isFalse, reason: '2028 has a 29th');
    expect(isBirthdayOn(leap, DateTime(2028, 2, 29)), isTrue);
  });

  test('first names for the wish', () {
    expect(firstName('Arnav Jaiswal'), 'Arnav');
    expect(firstName('  '), 'friend');
  });

  test('the account keeps the birthday (offline starts too)', () {
    const u = JarxUser('1', 'a@b.com', 'A', '', birthday: '2003-08-15');
    expect(JarxUser.fromJson(u.toJson()).birthday, '2003-08-15');
    expect(JarxUser.fromJson({'id': '1'}).birthday, '', reason: 'servers before 64');
  });

  test('on the birthday its page leads the Home card', () {
    final pages = homeCardPages(
        rewind: true, christmas: true, order: 'auto', now: DateTime(2026, 12, 20), birthday: true);
    expect(pages, [HomePage.birthday, HomePage.rewind, HomePage.christmas]);
    expect(homeCardPages(rewind: false, christmas: false, order: 'auto', now: DateTime(2027, 6, 1), birthday: true),
        [HomePage.birthday], reason: 'the card shows for the birthday alone');
  });
}
