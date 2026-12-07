import 'package:cardminder/services/update_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UpdateService.isApkNewerThan', () {
    test('is true for an APK of a newer version', () {
      expect(
        UpdateService.isApkNewerThan('CardMinder-1.4.8-arm64-v8a.apk', '1.4.7'),
        isTrue,
      );
      expect(
        UpdateService.isApkNewerThan('cardminder-v2.0.0.apk', '1.9.9'),
        isTrue,
      );
    });

    test('is false for an APK of the same or an older version', () {
      expect(
        UpdateService.isApkNewerThan('CardMinder-1.4.7-x86_64.apk', '1.4.7'),
        isFalse,
      );
      expect(
        UpdateService.isApkNewerThan(
            'CardMinder-1.3.0-All-Devices-Universal.apk', '1.4.7'),
        isFalse,
      );
    });

    test('is false when the file name has no version', () {
      expect(UpdateService.isApkNewerThan('cardminder.apk', '1.4.7'), isFalse);
    });
  });
}
