import 'dart:convert';
import 'dart:io';

import 'package:cardminder/models/app_settings.dart';
import 'package:cardminder/models/credit_card.dart';
import 'package:cardminder/services/backup_crypto.dart';
import 'package:cardminder/services/backup_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cardminder_backup_test');
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  Future<File> writeFile(String content) async {
    final file = File('${tempDir.path}/backup.cmbk');
    await file.writeAsString(content);
    return file;
  }

  Future<File> writeBackup(Map<String, dynamic> payload, String pin) {
    return writeFile(BackupCrypto.encrypt(jsonEncode(payload), pin));
  }

  final card = CreditCard(
    id: 'card-1',
    cardName: 'Travel Card',
    lastTransactionDate: DateTime(2026, 1, 15),
  );

  final validPayload = {
    'app': 'CardMinder',
    'version': 2,
    'exportDate': '2026-02-01T10:00:00.000',
    'cards': [card.toJson()],
    'settings': AppSettings(userName: 'Sam').toJson(),
  };

  Future<BackupException> restoreError(File file, String pin) async {
    try {
      await BackupService.decryptBackupFile(file: file, password: pin);
    } on BackupException catch (e) {
      return e;
    }
    fail('Expected a BackupException');
  }

  test('restored settings keep this device\'s backup folder', () {
    final backupData = BackupData(
      cards: [],
      settings: AppSettings(userName: 'Sam', backupPath: '/old/phone/folder'),
      exportDate: DateTime(2026, 2, 1),
    );
    final current = AppSettings(backupPath: '/this/phone/folder');

    final restored = backupData.settingsToRestore(current);

    expect(restored.userName, 'Sam');
    expect(restored.backupPath, '/this/phone/folder');
  });

  group('BackupService.canWriteToDirectory', () {
    test('is true for a writable folder and leaves no file behind', () async {
      expect(await BackupService.canWriteToDirectory(tempDir.path), isTrue);
      expect(tempDir.listSync(), isEmpty);
    });

    test('is false for a folder that does not exist', () async {
      final missing = '${tempDir.path}/missing';

      expect(await BackupService.canWriteToDirectory(missing), isFalse);
    });
  });

  group('BackupService.decryptBackupFile', () {
    test('restores cards and settings with the right password', () async {
      final file = await writeBackup(validPayload, '1234');

      final data =
          await BackupService.decryptBackupFile(file: file, password: '1234');

      expect(data.cards.single.cardName, 'Travel Card');
      expect(data.settings.userName, 'Sam');
      expect(data.exportDate, DateTime(2026, 2, 1, 10));
    });

    test('reports a wrong password as a wrong password', () async {
      final file = await writeBackup(validPayload, '1234');

      final error = await restoreError(file, '9999');

      expect(error.isWrongPassword, isTrue);
    });

    test('reports invalid card data without blaming the password', () async {
      final payload = {
        ...validPayload,
        'cards': [
          {'id': 'card-1'},
        ],
      };
      final file = await writeBackup(payload, '1234');

      final error = await restoreError(file, '1234');

      expect(error.isWrongPassword, isFalse);
      expect(error.message, contains('invalid'));
    });

    test('reports a file that is not a backup', () async {
      final file = await writeFile('just some notes');

      final error = await restoreError(file, '1234');

      expect(error.isWrongPassword, isFalse);
      expect(error.message, contains('not a CardMinder backup'));
    });

    test('reports a binary file with a backup header as not a backup', () async {
      final file = File('${tempDir.path}/binary.cmbk');
      await file.writeAsBytes([...utf8.encode('CMBK_V3:'), 0xff, 0xfe, 0x00]);

      final error = await restoreError(file, '1234');

      expect(error.isWrongPassword, isFalse);
      expect(error.message, contains('not a CardMinder backup'));
    });

    test('reports a file that cannot be read', () async {
      final file = File('${tempDir.path}/missing.cmbk');

      final error = await restoreError(file, '1234');

      expect(error.isWrongPassword, isFalse);
      expect(error.message, contains('Could not open'));
    });
  });

  group('BackupService.isCustomFolderMissing', () {
    test('is false without a custom folder', () {
      expect(
        BackupService.isCustomFolderMissing(AppSettings(), '/default'),
        isFalse,
      );
    });

    test('is false when the custom folder is used', () {
      final settings = AppSettings(backupPath: '/my/backups');
      expect(
        BackupService.isCustomFolderMissing(settings, '/my/backups'),
        isFalse,
      );
    });

    test('is true when backups fell back to another folder', () {
      final settings = AppSettings(backupPath: '/my/backups');
      expect(
        BackupService.isCustomFolderMissing(settings, '/default'),
        isTrue,
      );
    });
  });

  group('Picked backup folders', () {
    const internal = 'content://com.android.externalstorage.documents'
        '/tree/primary%3ADocuments%2FBackups';
    const sdCard = 'content://com.android.externalstorage.documents'
        '/tree/1A2B-3C4D%3ACardMinder';
    const storageRoot = 'content://com.android.externalstorage.documents'
        '/tree/primary%3A';

    test('are told apart from paths saved by older versions', () {
      expect(BackupService.isPickedFolder(internal), isTrue);
      expect(BackupService.isPickedFolder('/storage/emulated/0/Documents'),
          isFalse);
      expect(BackupService.isPickedFolder(''), isFalse);
    });

    test('get a readable name', () {
      expect(BackupService.describeFolder(internal), 'Documents/Backups');
      expect(BackupService.describeFolder(sdCard), 'SD card/CardMinder');
      expect(BackupService.describeFolder(storageRoot), 'Internal storage');
      expect(
        BackupService.describeFolder(
          'content://com.example.cloud/tree/My%20Backups',
        ),
        'My Backups',
      );
    });

    test('plain paths are shown as they are', () {
      expect(
        BackupService.describeFolder('/storage/emulated/0/Documents/Old'),
        '/storage/emulated/0/Documents/Old',
      );
    });

    test('count as missing when backups fell back to the default folder', () {
      final settings = AppSettings(backupPath: internal);
      expect(BackupService.isCustomFolderMissing(settings, internal), isFalse);
      expect(BackupService.isCustomFolderMissing(settings, '/default'), isTrue);
    });
  });
}
