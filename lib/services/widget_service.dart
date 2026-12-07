import 'dart:convert';
import 'package:home_widget/home_widget.dart';
import '../models/app_settings.dart';
import '../models/credit_card.dart';
import '../theme/app_theme.dart';
import 'settings_storage.dart';

class WidgetService {
  static const String appGroupId = 'group.com.gamerjagdish.cardminder';
  static const String androidWidgetName = 'CardMinderWidgetProvider';

  /// Saves the cards and widget settings for the Android widget and asks it
  /// to redraw. The widget filters, sorts and counts days left itself from
  /// each card's deadline, so it stays current without the app being opened.
  static Future<void> updateHomeWidget(
    List<CreditCard> cards, {
    AppSettings? settings,
  }) async {
    try {
      final config = settings ?? SettingsStorage.load();
      final cardsJson = jsonEncode(cards.map(_toWidgetJson).toList());

      await HomeWidget.setAppGroupId(appGroupId);
      await HomeWidget.saveWidgetData<String>('widget_cards_json', cardsJson);
      await HomeWidget.saveWidgetData<String>('widget_filter', config.widgetFilter);
      await HomeWidget.saveWidgetData<int>('widget_max_cards', config.widgetMaxCards);
      await HomeWidget.saveWidgetData<int>('total_cards', cards.length);

      await HomeWidget.updateWidget(
        name: androidWidgetName,
        androidName: androidWidgetName,
        qualifiedAndroidName: 'com.gamerjagdish.cardminder.$androidWidgetName',
      );
    } catch (_) {
      // The widget is optional; never let it break the app.
    }
  }

  static Map<String, dynamic> _toWidgetJson(CreditCard card) {
    final color = AppTheme.getCardColors(card.colorIndex).first;
    final rgbHex = (color.toARGB32() & 0xFFFFFF)
        .toRadixString(16)
        .padLeft(6, '0')
        .toUpperCase();

    return {
      'id': card.id,
      'name': card.cardName,
      'digits': card.lastFourDigits ?? '0000',
      'deadline': _deadlineDateString(card),
      'period': card.deactivationPeriodDays,
      'color': '#$rgbHex',
      'network': card.network,
      'bank': card.bankName ?? '',
    };
  }

  /// Deactivation deadline as a calendar date (yyyy-MM-dd).
  static String _deadlineDateString(CreditCard c) {
    final d = c.deactivationDate;
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year.toString().padLeft(4, '0')}-$mm-$dd';
  }
}
