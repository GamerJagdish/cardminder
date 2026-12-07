import 'dart:io';
import 'package:cardminder/models/credit_card.dart';
import 'package:cardminder/models/notification_log.dart';
import 'package:cardminder/services/notification_log_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory tempDir;
  late NotificationLogService service;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('notification_log_test');
    Hive.init(tempDir.path);
    await NotificationLogService.init();
    service = NotificationLogService();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await tempDir.delete(recursive: true);
  });

  CreditCard cardWithDaysLeft(int days) {
    final now = DateTime.now();
    return CreditCard(
      id: 'card_1',
      cardName: 'Test Card',
      lastTransactionDate: DateTime(now.year, now.month, now.day + days - 365),
    );
  }

  NotificationLog logFor(CreditCard card, int days, DateTime timestamp) {
    return NotificationLog(
      id: 'old_log',
      cardId: card.id,
      cardName: card.cardName,
      message: NotificationLog.messageFor(days),
      timestamp: timestamp,
      daysRemaining: days,
    );
  }

  group('NotificationLog.messageFor', () {
    test('describes upcoming deadlines', () {
      expect(NotificationLog.messageFor(1), '1 day left until deactivation');
      expect(NotificationLog.messageFor(7), '7 days left until deactivation');
    });

    test('says the card is deactivated once the deadline passes', () {
      expect(NotificationLog.messageFor(0), 'Card deactivated');
      expect(NotificationLog.messageFor(-12), 'Card deactivated');
    });
  });

  group('generateLogsForCards', () {
    test('logs an upcoming deadline once per day', () async {
      final card = cardWithDaysLeft(5);

      expect(await service.generateLogsForCards([card]), isTrue);
      expect(await service.generateLogsForCards([card]), isFalse);
      expect(service.loadLogs().single.daysRemaining, 5);
    });

    test('does not log cards far from their deadline', () async {
      expect(
        await service.generateLogsForCards([cardWithDaysLeft(31)]),
        isFalse,
      );
    });

    test('logs a passed deadline only once', () async {
      final card = cardWithDaysLeft(-3);
      final now = DateTime.now();
      final deadline = DateTime(now.year, now.month, now.day - 3);
      await service.saveLog(
        logFor(card, -1, deadline.add(const Duration(days: 2))),
      );

      expect(await service.generateLogsForCards([card]), isFalse);
      expect(service.loadLogs(), hasLength(1));
    });

    test('logs a passed deadline that has no entry yet', () async {
      final card = cardWithDaysLeft(-3);
      final now = DateTime.now();
      // An expiry log from an earlier deadline, before the card was used again.
      await service.saveLog(
        logFor(card, 0, DateTime(now.year, now.month, now.day - 30)),
      );

      expect(await service.generateLogsForCards([card]), isTrue);
      expect(service.loadLogs().first.message, 'Card deactivated');
    });

    test(
      'a log from the same date last year does not count as today',
      () async {
        final card = cardWithDaysLeft(5);
        final now = DateTime.now();
        await service.saveLog(
          logFor(card, 5, DateTime(now.year - 1, now.month, now.day)),
        );

        expect(await service.generateLogsForCards([card]), isTrue);
      },
    );
  });
}
