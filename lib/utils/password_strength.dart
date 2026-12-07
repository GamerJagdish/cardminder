import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../services/backup_crypto.dart';

enum PasswordStrengthLevel { weak, fair, strong }

/// A rough estimate of how long it would take to guess a backup password
/// offline, by trying every possible password of the same length and
/// character types.
class PasswordStrength {
  /// Shortest password allowed for new backups.
  static const int minLength = 8;

  /// Guesses per second for one high-end gaming GPU. It manages roughly
  /// 9 million PBKDF2-SHA256 guesses a second at 1,000 iterations, and each
  /// extra iteration slows it down by the same factor.
  static double get guessesPerSecond => 9e9 / BackupCrypto.pbkdf2Iterations;

  static const double _secondsPerYear = 365 * 24 * 3600;

  /// Well-known passwords and patterns, guessed almost instantly no matter
  /// how long they are.
  static const Set<String> _commonPasswords = {
    'password',
    'passw0rd',
    'qwerty',
    'qwertyuiop',
    'asdfghjkl',
    'iloveyou',
    'letmein',
    'welcome',
    'admin',
    'abc123',
    'monkey',
    'dragon',
    'football',
    'baseball',
    'sunshine',
    'princess',
    'starwars',
    'whatever',
    'trustno1',
    'cardminder',
    'backup',
    'secret',
    'computer',
    'internet',
    'superman',
    'batman',
    'master',
    'shadow',
    'michael',
    'jennifer',
    'india',
    'mumbai',
    'abcdefgh',
    'abcdefghij',
    '12345678',
    '123456789',
    '1234567890',
    '87654321',
    '11111111',
    '00000000',
    '12341234',
    '11223344',
    '01234567',
    'abcd1234',
    'asdf1234',
    'qwerty123',
    '1q2w3e4r',
    'zaq12wsx',
  };

  /// Look-alike swaps people use to disguise a word, like "p@ssw0rd".
  static const Map<String, String> _lookAlikes = {
    '@': 'a',
    '4': 'a',
    '3': 'e',
    '1': 'i',
    '!': 'i',
    '0': 'o',
    r'$': 's',
    '5': 's',
    '7': 't',
  };

  /// Number of characters as people see them, so an emoji counts once.
  static int characterCount(String password) => password.runes.length;

  /// Estimated seconds needed to guess the password.
  final double secondsToCrack;

  PasswordStrength._(this.secondsToCrack);

  factory PasswordStrength.of(String password) {
    if (password.isEmpty || _isCommon(password)) return PasswordStrength._(0);

    // log10 of the number of possible passwords, so long ones can't overflow.
    final log10Combinations =
        characterCount(password) *
        math.log(_characterSetSize(password)) /
        math.ln10;
    final log10Seconds =
        log10Combinations - math.log(guessesPerSecond) / math.ln10;
    return PasswordStrength._(
      math.pow(10.0, math.min(log10Seconds, 300.0)).toDouble(),
    );
  }

  PasswordStrengthLevel get level {
    // Uses the same rounding as [crackTimeText], so "about 1 year" is never
    // labelled weak and "about 1 thousand years" is never labelled fair.
    final years = (secondsToCrack / _secondsPerYear).round();
    if (years < 1) return PasswordStrengthLevel.weak;
    if (years < 1000) return PasswordStrengthLevel.fair;
    return PasswordStrengthLevel.strong;
  }

  /// Plain-language time, for example "about 3 weeks". Each unit is rounded
  /// before it is picked, so it never says "about 60 seconds".
  String get crackTimeText {
    final s = secondsToCrack;
    if (s < 0.5) return 'under a second';

    final seconds = s.round();
    if (seconds < 60) return _about(seconds, 'second');
    final minutes = (s / 60).round();
    if (minutes < 60) return _about(minutes, 'minute');
    final hours = (s / 3600).round();
    if (hours < 24) return _about(hours, 'hour');
    final days = (s / 86400).round();
    if (days < 14) return _about(days, 'day');
    final weeks = (s / (7 * 86400)).round();
    if (weeks < 9) return _about(weeks, 'week');
    final months = (s / (30 * 86400)).round();
    if (months < 12) return _about(months, 'month');
    final years = (s / _secondsPerYear).round();
    if (years < 1000) return _about(years, 'year');
    final thousands = (years / 1000).round();
    if (thousands < 1000) return 'about $thousands thousand years';
    return 'millions of years';
  }

  @visibleForTesting
  factory PasswordStrength.fromSeconds(double seconds) =>
      PasswordStrength._(seconds);

  static String _about(int n, String unit) =>
      'about $n $unit${n == 1 ? '' : 's'}';

  /// True for a well-known password, even when it is disguised with
  /// look-alike swaps ("p@ssw0rd"), extra digits or symbols ("password1!"),
  /// or repeats ("passwordpassword").
  static bool _isCommon(String password) {
    final lower = password.toLowerCase();
    final trimmed = _trimNonLetters(lower);
    final candidates = {
      lower,
      trimmed,
      _undoLookAlikes(lower),
      _undoLookAlikes(trimmed),
    };
    final isOneRepeatedCharacter = lower.runes.toSet().length == 1;
    return isOneRepeatedCharacter || candidates.any(_isCommonWordOrRepeat);
  }

  static bool _isCommonWordOrRepeat(String text) {
    if (text.length < 4) return false;
    if (_commonPasswords.contains(text)) return true;
    return _commonPasswords.any(
      (word) =>
          text.length % word.length == 0 &&
          text == word * (text.length ~/ word.length),
    );
  }

  static String _trimNonLetters(String text) =>
      text.replaceAll(RegExp(r'^[^a-z]+|[^a-z]+$'), '');

  static String _undoLookAlikes(String text) =>
      text.split('').map((c) => _lookAlikes[c] ?? c).join();

  /// How many different characters an attacker has to try per position,
  /// based on the kinds of characters the password uses.
  static int _characterSetSize(String password) {
    var size = 0;
    if (password.contains(RegExp('[a-z]'))) size += 26;
    if (password.contains(RegExp('[A-Z]'))) size += 26;
    if (password.contains(RegExp('[0-9]'))) size += 10;
    if (password.runes.any(_isAsciiSymbol)) size += 33;
    if (password.runes.any((rune) => rune > 127)) size += 100;
    return size == 0 ? 1 : size;
  }

  /// Space and the 32 ASCII punctuation marks, like ! @ # and ~.
  static bool _isAsciiSymbol(int rune) {
    if (rune < 32 || rune > 126) return false;
    return !RegExp('[a-zA-Z0-9]').hasMatch(String.fromCharCode(rune));
  }
}
