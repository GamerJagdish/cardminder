import 'dart:io';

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

  group('UpdateService.sha256FromDigest', () {
    test('returns the checksum from a sha256 digest', () {
      expect(UpdateService.sha256FromDigest('sha256:abc123'), 'abc123');
    });

    test('returns null for a missing or unknown digest', () {
      expect(UpdateService.sha256FromDigest(null), isNull);
      expect(UpdateService.sha256FromDigest('md5:abc123'), isNull);
    });
  });

  group('UpdateService.isValidApk', () {
    // SHA-256 of the bytes 'hello'.
    const helloSha256 =
        '2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824';

    late Directory tempDir;
    late File apk;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('cardminder_apk_test');
      apk = File('${tempDir.path}/CardMinder-1.4.8.apk');
      await apk.writeAsString('hello');
    });

    tearDown(() async {
      await tempDir.delete(recursive: true);
    });

    AppReleaseInfo releaseWith({required int size, String? sha256}) {
      return AppReleaseInfo(
        version: '1.4.8',
        apkUrl: 'https://example.com/CardMinder-1.4.8.apk',
        releaseNotes: '',
        apkFileName: 'CardMinder-1.4.8.apk',
        apkSizeBytes: size,
        apkSha256: sha256,
      );
    }

    test('accepts a file with matching size and checksum', () async {
      final release = releaseWith(size: 5, sha256: helloSha256);
      expect(await UpdateService.isValidApk(apk, release), isTrue);
    });

    test('accepts a file with matching size when there is no checksum',
        () async {
      expect(await UpdateService.isValidApk(apk, releaseWith(size: 5)), isTrue);
    });

    test('rejects a file with the wrong size', () async {
      expect(await UpdateService.isValidApk(apk, releaseWith(size: 6)), isFalse);
    });

    test('rejects a file with the wrong checksum', () async {
      final release = releaseWith(size: 5, sha256: '0' * 64);
      expect(await UpdateService.isValidApk(apk, release), isFalse);
    });

    test('rejects a missing file', () async {
      await apk.delete();
      expect(await UpdateService.isValidApk(apk, releaseWith(size: 5)), isFalse);
    });
  });
}
