import 'package:cardminder/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('NotificationService.reminderId', () {
    test('gives every reminder of every card its own id', () {
      final ids = <int>{
        for (var card = 0; card < 500; card++)
          for (var reminder = 0; reminder < 4; reminder++)
            NotificationService.reminderId(card, reminder),
      };

      expect(ids.length, 500 * 4);
    });

    test('never reuses the update or debug notification ids', () {
      expect(NotificationService.reminderId(0, 0),
          greaterThan(NotificationService.updateNotificationId));
      expect(NotificationService.reminderId(0, 0), greaterThan(99999));
    });
  });
}
