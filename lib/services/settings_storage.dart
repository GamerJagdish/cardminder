import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/app_settings.dart';

/// Where the user's settings are saved in Hive.
class SettingsStorage {
  static const String boxName = 'settings_box';
  static const String key = 'user_settings';

  /// Returns the saved settings, or defaults if none are saved yet.
  static AppSettings load() {
    if (!Hive.isBoxOpen(boxName)) return AppSettings();

    final raw = Hive.box<String>(boxName).get(key);
    if (raw == null) return AppSettings();

    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return AppSettings();
    }
  }
}
