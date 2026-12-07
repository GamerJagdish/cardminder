import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'notification_service.dart';
import 'update_service.dart';

/// Manages downloading GitHub release APKs with progress reporting and cancellation.
class UpdateDownloadManager extends ChangeNotifier {
  static final UpdateDownloadManager instance = UpdateDownloadManager._();
  UpdateDownloadManager._();

  AppReleaseInfo? currentRelease;
  bool isDownloading = false;
  double progress = 0.0;
  String statusText = '';
  String? downloadedApkPath;

  /// User-facing message for the last failed download, if any.
  String? errorMessage;
  HttpClient? _currentClient;
  DateTime _lastNotificationTime = DateTime.fromMillisecondsSinceEpoch(0);

  /// Increases with every new download and every cancel, so a download that
  /// was cancelled can tell it is stale and leave newer state alone.
  int _downloadId = 0;

  Future<void> startDownload(AppReleaseInfo release) async {
    if (isDownloading) return;

    final downloadId = ++_downloadId;
    bool isStale() => downloadId != _downloadId;

    currentRelease = release;
    isDownloading = true;
    progress = 0.0;
    statusText = 'Preparing download...';
    downloadedApkPath = null;
    errorMessage = null;
    notifyListeners();

    final client = HttpClient()..userAgent = 'CardMinder-App';
    _currentClient = client;
    IOSink? sink;
    File? partialFile;

    try {
      final extDir = await getExternalStorageDirectory();
      if (extDir == null) {
        throw Exception('Storage directory not available');
      }

      await UpdateService.cleanupOldApksExcept(release.apkFileName);

      final finalFilePath = '${extDir.path}/${release.apkFileName}';
      // Each download writes to its own temp file, so a cancelled one can
      // never touch the file of a newer one.
      partialFile = File('$finalFilePath.$downloadId.download');

      final uri = Uri.parse(release.apkUrl);
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.acceptHeader, 'application/octet-stream');
      final response = await request.close();

      if (response.statusCode != 200 &&
          response.statusCode != 302 &&
          response.statusCode != 206) {
        throw Exception('Server returned HTTP ${response.statusCode}');
      }

      final contentLength = response.contentLength > 0
          ? response.contentLength
          : release.apkSizeBytes;

      sink = partialFile.openWrite();
      int receivedBytes = 0;

      await for (final chunk in response) {
        if (isStale()) break;
        sink.add(chunk);
        receivedBytes += chunk.length;

        if (contentLength > 0) {
          progress = receivedBytes / contentLength;
          final percent = (progress * 100).toInt().clamp(0, 100);
          final receivedMb = (receivedBytes / (1024 * 1024)).toStringAsFixed(1);
          final totalMb = (contentLength / (1024 * 1024)).toStringAsFixed(1);
          statusText = '$percent% ($receivedMb / $totalMb MB)';

          final now = DateTime.now();
          if (now.difference(_lastNotificationTime).inMilliseconds >= 600) {
            _lastNotificationTime = now;
            NotificationService.showDownloadProgressNotification(
              versionName: release.version,
              progressPercent: percent,
              progressText: '$percent% ($receivedMb / $totalMb MB)',
            );
          }
        } else {
          final receivedMb = (receivedBytes / (1024 * 1024)).toStringAsFixed(1);
          statusText = '$receivedMb MB downloaded';
        }
        notifyListeners();
      }

      await sink.flush();
      await sink.close();
      sink = null;

      if (isStale()) {
        await _deleteQuietly(partialFile);
        return;
      }

      if (!await UpdateService.isValidApk(partialFile, release)) {
        throw const _ApkMismatchException();
      }

      final finalFile = File(finalFilePath);
      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      await partialFile.rename(finalFilePath);
      if (isStale()) return;

      downloadedApkPath = finalFilePath;
      isDownloading = false;
      progress = 1.0;
      statusText = 'Download complete';
      notifyListeners();

      await NotificationService.showDownloadCompleteNotification(
        versionName: release.version,
        filePath: finalFilePath,
      );
    } catch (e) {
      debugPrint('Update download failed: $e');
      try {
        await sink?.close();
      } catch (_) {}
      if (partialFile != null) await _deleteQuietly(partialFile);
      if (isStale()) return;

      isDownloading = false;
      statusText = '';
      errorMessage = e is _ApkMismatchException
          ? 'The download was damaged or incomplete. Please try again.'
          : 'Download failed. Check your connection and try again.';
      notifyListeners();
      await NotificationService.cancelDownloadProgressNotification();
    } finally {
      client.close(force: true);
      if (identical(_currentClient, client)) _currentClient = null;
    }
  }

  void cancelDownload() {
    if (!isDownloading) return;
    _downloadId++;
    isDownloading = false;
    statusText = 'Download cancelled';
    _currentClient?.close(force: true);
    _currentClient = null;
    notifyListeners();
    NotificationService.cancelDownloadProgressNotification();
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}

/// The downloaded file's size or checksum didn't match the release.
class _ApkMismatchException implements Exception {
  const _ApkMismatchException();
}
