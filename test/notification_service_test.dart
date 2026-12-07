import 'package:cardminder/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

void main() {
  group('NotificationService.reminderId', () {
    test('gives each reminder of a card its own id', () {
      final ids = {
        for (var i = 0; i < 4; i++) NotificationService.reminderId('card-a', i),
      };
      expect(ids.length, 4);
    });

    test('does not depend on where the card is in the list', () {
      expect(
        NotificationService.reminderId('card-a', 2),
        NotificationService.reminderId('card-a', 2),
      );
      expect(
        NotificationService.reminderId('card-a', 0),
        isNot(NotificationService.reminderId('card-b', 0)),
      );
    });

    test('keeps realistic card ids apart', () {
      const uuid = Uuid();
      final cardIds = List.generate(
        200,
        (i) => uuid.v5(Namespace.url.value, 'card-$i'),
      );
      final ids = {
        for (final cardId in cardIds)
          for (var i = 0; i < 4; i++) NotificationService.reminderId(cardId, i),
      };
      expect(ids.length, cardIds.length * 4);
    });

    test('never reuses the update or debug notification ids', () {
      expect(NotificationService.reminderId('', 0), greaterThan(99999));
      expect(
        NotificationService.reminderId('', 0),
        greaterThan(NotificationService.updateNotificationId),
      );
    });
  });
}
