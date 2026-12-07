import 'package:cardminder/utils/password_strength.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PasswordStrength', () {
    test('a 4-digit PIN is guessed in under a second', () {
      final strength = PasswordStrength.of('4821');
      expect(strength.crackTimeText, 'under a second');
      expect(strength.level, PasswordStrengthLevel.weak);
    });

    test('8 lowercase letters take about a month', () {
      final strength = PasswordStrength.of('kqzvbnmt');
      expect(strength.crackTimeText, 'about 4 weeks');
      expect(strength.level, PasswordStrengthLevel.weak);
    });

    test('8 mixed letters and digits are fair', () {
      final strength = PasswordStrength.of('kQ7vbN2t');
      expect(strength.level, PasswordStrengthLevel.fair);
      expect(strength.crackTimeText, endsWith('years'));
    });

    test('12 lowercase letters are strong', () {
      final strength = PasswordStrength.of('kqzvbnmtrwxp');
      expect(strength.level, PasswordStrengthLevel.strong);
      expect(strength.crackTimeText, contains('thousand years'));
    });

    test('very long passwords do not overflow', () {
      final strength = PasswordStrength.of(
        'Correct-Horse-Battery-Staple-9!' * 20,
      );
      expect(strength.crackTimeText, 'millions of years');
      expect(strength.level, PasswordStrengthLevel.strong);
    });

    test('common passwords are weak however long they are', () {
      for (final password in [
        'password',
        'Password123!',
        '12345678',
        'aaaaaaaaaaaa',
        'P@ssword1',
        'P@ssw0rd',
        'passwordpassword',
        'Abcd1234',
        '!!Qwerty123',
      ]) {
        expect(
          PasswordStrength.of(password).level,
          PasswordStrengthLevel.weak,
          reason: password,
        );
      }
    });

    test('counts an emoji as one character', () {
      const emoji = '\u{1F600}';
      expect(PasswordStrength.characterCount(emoji * 4), 4);
      expect(PasswordStrength.of(emoji * 8).level, PasswordStrengthLevel.weak);
    });

    test('rounds before picking the unit', () {
      const year = 365 * 24 * 3600.0;
      PasswordStrength after(double seconds) =>
          PasswordStrength.fromSeconds(seconds);

      expect(after(59.6).crackTimeText, 'about 1 minute');
      expect(after(364 * 86400.0).crackTimeText, 'about 1 year');
      expect(after(999.7 * year).crackTimeText, 'about 1 thousand years');
      expect(after(999.7 * year).level, PasswordStrengthLevel.strong);
      expect(after(999700 * year).crackTimeText, 'millions of years');
    });
  });
}
