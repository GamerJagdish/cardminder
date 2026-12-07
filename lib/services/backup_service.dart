import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/credit_card.dart';
import '../models/app_settings.dart';
import 'backup_crypto.dart';

class BackupData {
  final List<CreditCard> cards;
  final AppSettings settings;
  final DateTime exportDate;

  BackupData({
    required this.cards,
    required this.settings,
    required this.exportDate,
  });

  /// The backed-up settings to apply on this device. The backup folder is
  /// device-specific, so the [current] one is kept.
  AppSettings settingsToRestore(AppSettings current) {
    return settings.copyWith(backupPath: current.backupPath);
  }
}

class BackupResult {
  final bool success;
  final String? filePath;
  final String? fileName;
  final String? errorMessage;
  final File? file;

  /// True when the custom backup folder was unavailable and the backup was
  /// saved in the default folder instead.
  final bool usedDefaultFolderInstead;

  BackupResult({
    required this.success,
    this.filePath,
    this.fileName,
    this.errorMessage,
    this.file,
    this.usedDefaultFolderInstead = false,
  });
}

/// A failed restore, with a [message] that can be shown to the user.
class BackupException implements Exception {
  final String message;

  /// True when the password may be wrong, so the user should try another one.
  final bool isWrongPassword;

  const BackupException(this.message, {this.isWrongPassword = false});

  @override
  String toString() => message;
}

class BackupService {
  static const MethodChannel _channel =
      MethodChannel('com.gamerjagdish.cardminder/file_utils');
  static const String _notABackupMessage =
      'The selected file is not a CardMinder backup.';

  /// Resolves the default persistent backup directory (public Documents/CardMinder on Android)
  static Future<String> getDefaultBackupDirectory() async {
    try {
      if (Platform.isAndroid) {
        // 1. Target public user-accessible Documents/CardMinder
        final publicDocs =
            Directory('/storage/emulated/0/Documents/CardMinder');
        try {
          if (!await publicDocs.exists()) {
            await publicDocs.create(recursive: true);
          }
          return publicDocs.path;
        } catch (_) {
          // 2. Fallback to public Download/CardMinder if Documents has permission restrictions
          try {
            final publicDownloads =
                Directory('/storage/emulated/0/Download/CardMinder');
            if (!await publicDownloads.exists()) {
              await publicDownloads.create(recursive: true);
            }
            return publicDownloads.path;
          } catch (_) {
            // 3. Fallback to app external storage
          }
        }

        final ext = await getExternalStorageDirectory();
        if (ext != null) {
          final cardMinderBackups = Directory('${ext.path}/CardMinder');
          if (!await cardMinderBackups.exists()) {
            await cardMinderBackups.create(recursive: true);
          }
          return cardMinderBackups.path;
        }
      }

      final docs = await getApplicationDocumentsDirectory();
      final backups = Directory('${docs.path}/CardMinder');
      if (!await backups.exists()) {
        await backups.create(recursive: true);
      }
      return backups.path;
    } catch (_) {
      final temp = await getTemporaryDirectory();
      return temp.path;
    }
  }

  /// Normalizes a directory path by trimming whitespace and removing trailing slashes.
  static String normalizePath(String path) {
    var p = path.trim();
    while (p.length > 1 && (p.endsWith('/') || p.endsWith('\\'))) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }

  /// Returns true if the given path matches the default backup directory.
  static Future<bool> isDefaultDirectory(String path) async {
    if (path.trim().isEmpty) return true;
    final defaultDir = await getDefaultBackupDirectory();
    return normalizePath(path) == normalizePath(defaultDir);
  }

  /// Returns the configured backup directory or fallback to default
  static Future<String> getEffectiveBackupDirectory(AppSettings settings) async {
    if (settings.backupPath.isNotEmpty) {
      final dir = Directory(settings.backupPath);
      if (await dir.exists()) {
        return normalizePath(settings.backupPath);
      }
      try {
        await dir.create(recursive: true);
        return normalizePath(settings.backupPath);
      } catch (_) {
        // Fallback to default if custom path is inaccessible
      }
    }
    return normalizePath(await getDefaultBackupDirectory());
  }

  /// True when a custom backup folder is set but [effectiveDirectory] (from
  /// [getEffectiveBackupDirectory]) had to fall back to the default folder.
  static bool isCustomFolderMissing(
    AppSettings settings,
    String effectiveDirectory,
  ) =>
      settings.backupPath.isNotEmpty &&
      effectiveDirectory != normalizePath(settings.backupPath);

  /// Returns true if the app can create files in the folder at [path].
  static Future<bool> canWriteToDirectory(String path) async {
    final probe = File('$path/.cardminder_write_test');
    try {
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Encrypts all card and settings data and saves directly to the backup folder.
  static Future<BackupResult> createLocalBackup({
    required List<CreditCard> cards,
    required AppSettings settings,
    required String password,
  }) async {
    try {
      final targetDirPath = await getEffectiveBackupDirectory(settings);
      final targetDir = Directory(targetDirPath);
      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }
      if (!await canWriteToDirectory(targetDirPath)) {
        return BackupResult(
          success: false,
          errorMessage: 'CardMinder cannot save files in $targetDirPath. '
              'Choose another backup folder or reset to the default one.',
        );
      }

      final payload = {
        'app': 'CardMinder',
        'version': 2,
        'exportDate': DateTime.now().toIso8601String(),
        'cards': cards.map((c) => c.toJson()).toList(),
        'settings': settings.toJson(),
      };

      final jsonStr = jsonEncode(payload);
      // Key derivation is slow on purpose, so keep it off the UI thread.
      final backupContent =
          await Isolate.run(() => BackupCrypto.encrypt(jsonStr, password));

      final timeStampStr = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
      final fileName = 'CardMinder_Backup_$timeStampStr.cmbk';
      final file = File('${targetDir.path}/$fileName');

      await file.writeAsString(backupContent);

      return BackupResult(
        success: true,
        filePath: file.path,
        fileName: fileName,
        file: file,
        usedDefaultFolderInstead: isCustomFolderMissing(settings, targetDirPath),
      );
    } catch (e) {
      return BackupResult(
        success: false,
        errorMessage: e.toString().replaceAll('FormatException: ', ''),
      );
    }
  }

  /// Shares an existing backup file
  static Future<void> shareBackupFile({
    required File file,
    required String fileName,
  }) async {
    final xFile = XFile(file.path);
    await SharePlus.instance.share(
      ShareParams(
        files: [xFile],
        subject: 'CardMinder Backup ($fileName)',
        text: 'CardMinder Backup file',
      ),
    );
  }

  /// Opens the backup folder in the native Android file manager
  static Future<bool> openBackupFolder(String folderPath) async {
    try {
      if (Platform.isAndroid) {
        final res = await _channel.invokeMethod<bool>(
          'openFolder',
          {'path': folderPath},
        );
        return res ?? false;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Opens file picker to let user pick a .cmbk file. Returns the picked File or null.
  static Future<File?> pickBackupFile({String? initialDirectory}) async {
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.any,
        initialDirectory: initialDirectory,
      );

      if (picked == null || picked.path == null) {
        return null;
      }

      return File(picked.path!);
    } catch (e) {
      return null;
    }
  }

  /// Checks if a file is a valid CardMinder backup file without requiring the password
  static Future<bool> isValidBackupFile(File file) async {
    try {
      if (!await file.exists()) return false;
      final stream = file.openRead(0, BackupCrypto.currentHeader.length);
      final bytes = await stream.first;
      final header = utf8.decode(bytes, allowMalformed: true);
      return BackupCrypto.hasBackupHeader(header);
    } catch (_) {
      return false;
    }
  }

  /// Decrypts and parses a backup file with the user's password.
  ///
  /// Throws a [BackupException] with a message for the user if it fails.
  static Future<BackupData> decryptBackupFile({
    required File file,
    required String password,
  }) async {
    final rawContent = await _readBackupFile(file);
    final String decryptedJsonStr;
    try {
      // Key derivation is slow on purpose, so keep it off the UI thread.
      decryptedJsonStr =
          await Isolate.run(() => BackupCrypto.decrypt(rawContent, password));
    } on FormatException {
      throw const BackupException(_notABackupMessage);
    } on BackupDecryptionException {
      throw const BackupException(
        'Incorrect password, or the backup file is damaged. Please try again.',
        isWrongPassword: true,
      );
    }
    return _parseBackupJson(decryptedJsonStr);
  }

  static Future<String> _readBackupFile(File file) async {
    final List<int> bytes;
    try {
      bytes = await file.readAsBytes();
    } on FileSystemException {
      throw const BackupException(
        'Could not open the backup file. Check that it still exists and try again.',
      );
    }

    try {
      return utf8.decode(bytes).trim();
    } on FormatException {
      // The file is not text, so it cannot be a backup.
      throw const BackupException(_notABackupMessage);
    }
  }

  static BackupData _parseBackupJson(String jsonStr) {
    try {
      final dataMap = jsonDecode(jsonStr) as Map<String, dynamic>;
      if (dataMap['app'] != 'CardMinder') {
        throw const FormatException('Unrecognized backup payload.');
      }

      final List<dynamic> cardsListRaw = dataMap['cards'] ?? [];
      final restoredCards = cardsListRaw
          .map((item) => CreditCard.fromJson(Map<String, dynamic>.from(item)))
          .toList();

      final settingsRaw = Map<String, dynamic>.from(dataMap['settings'] ?? {});
      final restoredSettings = AppSettings.fromJson(settingsRaw);

      final exportDateStr = dataMap['exportDate'] as String?;
      final exportDate = exportDateStr != null
          ? DateTime.parse(exportDateStr)
          : DateTime.now();

      return BackupData(
        cards: restoredCards,
        settings: restoredSettings,
        exportDate: exportDate,
      );
    } catch (_) {
      throw const BackupException(
        'The backup was unlocked, but its data is invalid or from a newer '
        'version of CardMinder.',
      );
    }
  }
}
