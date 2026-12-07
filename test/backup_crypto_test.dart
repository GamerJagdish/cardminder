import 'dart:convert';

import 'package:cardminder/services/backup_crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const plainText = '{"app":"CardMinder","cards":[]}';

  // Made with the old CMBK_V2 code, PIN 1234, before the format changed.
  const legacyBackup = 'CMBK_V2:RgEiFSD6wZFJTXbgMJEt0vF3+W0+SCCS9kFmC2XK5+4=';

  group('BackupCrypto', () {
    test('new backups round-trip with the right password', () {
      final content = BackupCrypto.encrypt(plainText, '1234');

      expect(content, startsWith(BackupCrypto.currentHeader));
      expect(BackupCrypto.decrypt(content, '1234'), plainText);
    });

    test('same data and password give different output each time', () {
      final first = BackupCrypto.encrypt(plainText, '1234');
      final second = BackupCrypto.encrypt(plainText, '1234');

      expect(first, isNot(second));
    });

    test('wrong password fails', () {
      final content = BackupCrypto.encrypt(plainText, '1234');

      expect(
        () => BackupCrypto.decrypt(content, '4321'),
        throwsA(isA<BackupDecryptionException>()),
      );
    });

    test('tampered data fails', () {
      final content = BackupCrypto.encrypt(plainText, '1234');
      final bytes =
          base64Decode(content.substring(BackupCrypto.currentHeader.length));
      bytes[bytes.length - 1] ^= 0x01;
      final tampered = '${BackupCrypto.currentHeader}${base64Encode(bytes)}';

      expect(
        () => BackupCrypto.decrypt(tampered, '1234'),
        throwsA(isA<BackupDecryptionException>()),
      );
    });

    test('legacy backups still decrypt', () {
      expect(BackupCrypto.decrypt(legacyBackup, '1234'), plainText);
    });

    test('legacy backup with wrong PIN fails', () {
      expect(
        () => BackupCrypto.decrypt(legacyBackup, '0000'),
        throwsA(isA<BackupDecryptionException>()),
      );
    });

    test('every wrong PIN on a legacy backup is reported as wrong', () {
      for (var i = 0; i < 10000; i++) {
        final pin = i.toString().padLeft(4, '0');
        if (pin == '1234') continue;
        expect(
          () => BackupCrypto.decrypt(legacyBackup, pin),
          throwsA(isA<BackupDecryptionException>()),
          reason: 'PIN $pin',
        );
      }
    });

    test('content without a backup header is rejected', () {
      expect(
        () => BackupCrypto.decrypt('hello', '1234'),
        throwsFormatException,
      );
      expect(BackupCrypto.hasBackupHeader('hello'), isFalse);
    });
  });
}
