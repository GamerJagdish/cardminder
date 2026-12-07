import 'dart:convert';
import 'dart:io';
import 'package:cardminder/models/app_settings.dart';
import 'package:cardminder/services/settings_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('settings_storage_test');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await tempDir.delete(recursive: true);
  });

  test('returns defaults when the settings box is not open', () {
    expect(SettingsStorage.load().notificationsEnabled, isTrue);
  });

  test('returns the saved settings', () async {
    final box = await Hive.openBox<String>(SettingsStorage.boxName);
    final saved = AppSettings(notificationsEnabled: false, notify30Days: false);
    await box.put(SettingsStorage.key, jsonEncode(saved.toJson()));

    final loaded = SettingsStorage.load();

    expect(loaded.notificationsEnabled, isFalse);
    expect(loaded.notify30Days, isFalse);
    expect(loaded.notify14Days, isTrue);
  });

  test('returns defaults when the saved value is corrupt', () async {
    final box = await Hive.openBox<String>(SettingsStorage.boxName);
    await box.put(SettingsStorage.key, 'not json');

    expect(SettingsStorage.load().notificationsEnabled, isTrue);
  });
}
