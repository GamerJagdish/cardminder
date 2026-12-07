import 'package:flutter_test/flutter_test.dart';
import 'package:cardminder/models/credit_card.dart';

void main() {
  group('CreditCard Model Calculations Test', () {
    test('Calculates exactly 365 days remaining when last transaction was today', () {
      final now = DateTime.now();
      final card = CreditCard(
        id: '1',
        cardName: 'Citi Rewards',
        lastFourDigits: '7712',
        lastTransactionDate: now,
        network: 'Mastercard',
        expiryMonth: '12',
        expiryYear: '28',
      );

      expect(card.daysRemaining, equals(365));
      expect(card.status, equals(UrgencyStatus.safe));
      expect(card.elapsedProgress, equals(0.0));
      expect(card.expiryDateString, equals('12/28'));
    });

    test('Calculates remaining days correctly for past date', () {
      final pastDate = DateTime.now().subtract(const Duration(days: 350));
      final card = CreditCard(
        id: '2',
        cardName: 'Swiggy HDFC',
        lastFourDigits: '4821',
        lastTransactionDate: pastDate,
        network: 'Visa',
      );

      expect(card.daysRemaining, equals(15));
      expect(card.status, equals(UrgencyStatus.critical));
    });

    test('Calculates remaining days correctly for custom deactivation period (90 days)', () {
      final now = DateTime.now();
      final card = CreditCard(
        id: '3',
        cardName: 'Amex Platinum',
        lastTransactionDate: now.subtract(const Duration(days: 60)),
        deactivationPeriodDays: 90,
      );

      expect(card.daysRemaining, equals(30));
      expect(card.deactivationPeriodDays, equals(90));
      final deadline = DateTime(now.year, now.month, now.day + 30);
      expect(card.deactivationDate, equals(DateTime.utc(deadline.year, deadline.month, deadline.day)));
    });

    test('Counts calendar days across a DST change', () {
      // Clocks fall back in early November in US time zones.
      final card = CreditCard(
        id: '4',
        cardName: 'DST Card',
        lastTransactionDate: DateTime(2026, 6, 1, 14, 30),
        deactivationPeriodDays: 180,
      );

      expect(card.deactivationDate, equals(DateTime.utc(2026, 11, 28)));
      expect(card.daysRemainingOn(DateTime(2026, 11, 10, 8)), equals(18));
      expect(card.daysRemainingOn(DateTime(2026, 11, 27, 23, 59)), equals(1));
      expect(card.daysRemainingOn(DateTime(2026, 11, 28)), equals(0));
      expect(card.daysRemainingOn(DateTime(2026, 12, 3)), equals(-5));
    });

    test('Shows zero days left for an expired card', () {
      final card = CreditCard(
        id: '6',
        cardName: 'Expired Card',
        lastTransactionDate: DateTime.now().subtract(const Duration(days: 380)),
      );

      expect(card.daysRemaining, isNegative);
      expect(card.displayDaysRemaining, equals(0));
      expect(card.status, equals(UrgencyStatus.expired));
    });

    test('Deadline ignores the time of day of the last transaction', () {
      final card = CreditCard(
        id: '5',
        cardName: 'Late Night Card',
        lastTransactionDate: DateTime(2026, 11, 20, 23, 30),
        deactivationPeriodDays: 180,
      );

      expect(card.deactivationDate, equals(DateTime.utc(2027, 5, 19)));
      expect(card.daysRemainingOn(DateTime(2027, 5, 18, 9)), equals(1));
    });

    test('Successfully restores old card JSON without deactivationPeriodDays and defaults to 365', () {
      final oldJson = {
        'id': 'old-card-1',
        'cardName': 'Old Card',
        'lastFourDigits': '1234',
        'lastTransactionDate': DateTime.now().toIso8601String(),
        'colorIndex': 0,
        'bankName': 'HDFC',
        'cardType': 'Credit Card',
        'network': 'Visa',
        'expiryMonth': '10',
        'expiryYear': '27',
      };

      final restoredCard = CreditCard.fromJson(oldJson);
      expect(restoredCard.deactivationPeriodDays, equals(365));
      expect(restoredCard.cardName, equals('Old Card'));
    });

    test('Successfully imports old card data with random number/integer expiryMonth without breaking', () {
      final oldJsonWithRandomNumberMonth = {
        'id': 'old-card-random-month',
        'cardName': 'Legacy Card',
        'lastFourDigits': 5678,
        'lastTransactionDate': DateTime.now().toIso8601String(),
        'colorIndex': 0,
        'cardType': 'Debit Card',
        'network': 'Mastercard',
        'expiryMonth': 99,
        'expiryYear': 30,
      };

      final restoredCard = CreditCard.fromJson(oldJsonWithRandomNumberMonth);
      expect(restoredCard.expiryMonth, equals('99'));
      expect(restoredCard.expiryYear, equals('30'));
      expect(restoredCard.lastFourDigits, equals('5678'));
      expect(restoredCard.expiryDateString, equals('99/30'));
    });
  });
}
