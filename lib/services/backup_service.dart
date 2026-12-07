import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'package:android_file_picker/android_file_picker.dart';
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
  final String? fileName;

  /// Where the backup was saved, in a form the user can read.
  final String? folderName;

  /// The encrypted backup file content, kept for sharing.
  final String? content;
  final String? errorMessage;

  /// True when the custom backup folder was unavailable and the backup was
  /// saved in the default folder instead.
  final bool usedDefaultFolderInstead;

  BackupResult({
    required this.success,
    this.fileName,
    this.folderName,
    this.content,
    this.errorMessage,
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

  /// True for a folder picked with the system folder picker, stored as a
  /// `content://` URI. Older versions stored a plain path instead.
  static bool isPickedFolder(String folder) => folder.startsWith('content://');

  /// A readable name for a backup folder, such as "Documents/Backups".
  static String describeFolder(String folder) {
    if (!isPickedFolder(folder)) return folder;
    final uri = Uri.parse(folder);
    final segments = uri.pathSegments;
    final treeIndex = segments.indexOf('tree');
    if (treeIndex == -1 || treeIndex + 1 >= segments.length) return folder;
    final treeId = segments[treeIndex + 1];
    if (uri.host != 'com.android.externalstorage.documents') return treeId;

    // Device storage ids look like "primary:Documents/Backups" for internal
    // storage and "1A2B-3C4D:Backups" for an SD card.
    final colon = treeId.indexOf(':');
    final volume = colon == -1 ? treeId : treeId.substring(0, colon);
    final path = colon == -1 ? '' : treeId.substring(colon + 1);
    final storage = volume == 'primary' ? 'Internal storage' : 'SD card';
    if (path.isEmpty) return storage;
    return volume == 'primary' ? path : '$storage/$path';
  }

  /// Opens the system folder picker and returns the picked backup folder,
  /// or null if the user cancelled. The app keeps write access to it.
  static Future<String?> pickBackupFolder() async {
    final uri = await FilePicker.pickDirectory(
      dialogTitle: 'Select Backup Folder',
      androidOptions: const FilePickerAndroidOptions(
        safOptions: AndroidSAFOptions(
          grant: AndroidSAFGrant.lifetime,
          accessMode: AndroidSAFAccessMode.readWrite,
        ),
      ),
    );
    if (uri == null) return null;
    return uri.isScheme('file') ? uri.toFilePath() : uri.toString();
  }

  /// Gives up the app's access to a picked [folder] it no longer uses.
  /// Android limits how many folders an app can keep access to.
  static Future<void> releaseFolder(String folder) async {
    if (!isPickedFolder(folder)) return;
    if (FilePickerPlatform.instance case final FilePickerAndroid picker) {
      try {
        await picker.releaseSAFGrant(folder);
      } on PlatformException {
        // The access was already gone, which is the goal anyway.
      }
    }
  }

  /// Returns the configured backup directory or fallback to default
  static Future<String> getEffectiveBackupDirectory(AppSettings settings) async {
    if (isPickedFolder(settings.backupPath)) {
      if (await canWriteToDirectory(settings.backupPath)) {
        return settings.backupPath;
      }
    } else if (settings.backupPath.isNotEmpty) {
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
    if (isPickedFolder(path)) {
      try {
        final canWrite = await _channel.invokeMethod<bool>(
          'canWriteToFolder',
          {'uri': path},
        );
        return canWrite ?? false;
      } on PlatformException {
        return false;
      }
    }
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
      final isPicked = isPickedFolder(targetDirPath);
      if (!isPicked) {
        await Directory(targetDirPath).create(recursive: true);
        if (!await canWriteToDirectory(targetDirPath)) {
          return BackupResult(
            success: false,
            errorMessage: 'CardMinder cannot save files in $targetDirPath. '
                'Choose another backup folder or reset to the default one.',
          );
        }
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
      if (isPicked) {
        await _channel.invokeMethod<void>('writeFileToFolder', {
          'uri': targetDirPath,
          'fileName': fileName,
          'content': utf8.encode(backupContent),
        });
      } else {
        await File('$targetDirPath/$fileName').writeAsString(backupContent);
      }

      return BackupResult(
        success: true,
        fileName: fileName,
        folderName: describeFolder(targetDirPath),
        content: backupContent,
        usedDefaultFolderInstead: isCustomFolderMissing(settings, targetDirPath),
      );
    } on PlatformException catch (e) {
      return BackupResult(
        success: false,
        errorMessage: 'Could not save the backup: ${e.message ?? e.code}',
      );
    } catch (e) {
      return BackupResult(
        success: false,
        errorMessage: e.toString().replaceAll('FormatException: ', ''),
      );
    }
  }

  /// Shares a backup that was just created.
  static Future<void> shareBackupFile({
    required String content,
    required String fileName,
  }) async {
    final xFile = XFile.fromData(
      utf8.encode(content),
      mimeType: 'application/octet-stream',
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [xFile],
        // Files made from data lose their name unless it is set here.
        fileNameOverrides: [fileName],
        subject: 'CardMinder Backup ($fileName)',
        text: 'CardMinder Backup file',
      ),
    );
  }

  /// Opens file picker to let user pick a .cmbk file. Returns the picked File or null.
  static Future<File?> pickBackupFile() async {
    try {
      final picked = await FilePicker.pickFile(type: FileType.any);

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
