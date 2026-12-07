import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/app_settings.dart';
import '../models/credit_card.dart';
import '../services/notification_service.dart';
import '../services/settings_storage.dart';
import '../services/widget_service.dart';

class SettingsNotifier extends Notifier<AppSettings> {
  static const String _boxName = SettingsStorage.boxName;
  static const String _key = SettingsStorage.key;

  static Future<void> init() async {
    await Hive.openBox<String>(_boxName);
  }

  Box<String> get _box => Hive.box<String>(_boxName);

  @override
  AppSettings build() => SettingsStorage.load();

  Future<void> updateSettings(AppSettings newSettings, List<CreditCard> cards) async {
    final previous = state;
    state = newSettings;
    await _box.put(_key, jsonEncode(newSettings.toJson()));

    // Theme and other visual changes don't affect the widget or reminders,
    // so only resync those when a setting they use has changed.
    if (_widgetSettingsChanged(previous, newSettings)) {
      WidgetService.updateHomeWidget(cards, settings: newSettings);
    }
    if (_reminderSettingsChanged(previous, newSettings)) {
      NotificationService.syncCardNotifications(cards, settings: newSettings);
    }
  }

  /// Pushes the current settings and [cards] to the widget and reminders.
  void syncServices(List<CreditCard> cards) {
    WidgetService.updateHomeWidget(cards, settings: state);
    NotificationService.syncCardNotifications(cards, settings: state);
  }

  static bool _widgetSettingsChanged(AppSettings a, AppSettings b) =>
      a.widgetFilter != b.widgetFilter || a.widgetMaxCards != b.widgetMaxCards;

  static bool _reminderSettingsChanged(AppSettings a, AppSettings b) =>
      a.notificationsEnabled != b.notificationsEnabled ||
      a.notify30Days != b.notify30Days ||
      a.notify14Days != b.notify14Days ||
      a.notify7Days != b.notify7Days ||
      a.notify1Day != b.notify1Day;
}

final settingsNotifierProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);
