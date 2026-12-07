import 'dart:convert';
import 'package:hive_flutter/hive_flutter.dart';
import '../models/credit_card.dart';

class StorageService {
  static const String _boxName = 'cards_box';

  // Hive returns values sorted by key, so the card order is kept separately.
  static const String _orderBoxName = 'card_order_box';
  static const String _cardIdsKey = 'card_ids';
  static const String _sortModeKey = 'sort_mode';

  static Future<void> init() async {
    await Hive.initFlutter();
    await openBoxes();
  }

  /// Opens the boxes this service uses. Hive must already be initialised.
  static Future<void> openBoxes() async {
    await Hive.openBox<String>(_boxName);
    await Hive.openBox<String>(_orderBoxName);
  }

  Box<String> get _box => Hive.box<String>(_boxName);
  Box<String> get _orderBox => Hive.box<String>(_orderBoxName);

  List<CreditCard> loadCards() {
    final cards = <CreditCard>[];
    for (var value in _box.values) {
      try {
        final Map<String, dynamic> jsonMap = jsonDecode(value);
        cards.add(CreditCard.fromJson(jsonMap));
      } catch (e) {
        // Skip corrupted records
      }
    }
    return _inSavedOrder(cards);
  }

  Future<void> saveCard(CreditCard card) async {
    final jsonString = jsonEncode(card.toJson());
    await _box.put(card.id, jsonString);

    // Save the loaded order: a new card goes last, and cards stored before
    // the order existed (older app versions) keep their current places.
    await saveCardOrder(loadCards());
  }

  Future<void> saveCardOrder(List<CreditCard> cards) async {
    await _saveCardIds(cards.map((card) => card.id).toList());
  }

  /// Replaces every stored card with [cards].
  ///
  /// The new cards are written in one step before the old ones are removed,
  /// so a failed write never leaves the user without cards.
  Future<void> replaceAllCards(List<CreditCard> cards) async {
    final entries = {
      for (final card in cards) card.id: jsonEncode(card.toJson()),
    };
    final staleKeys =
        _box.keys.where((key) => !entries.containsKey(key)).toList();
    await _box.putAll(entries);
    await _box.deleteAll(staleKeys);
    await saveCardOrder(cards);
  }

  Future<void> deleteCard(String id) async {
    await _box.delete(id);
    await _saveCardIds(_loadCardIds()..remove(id));
  }

  Future<void> clearAll() async {
    await _box.clear();
    await _orderBox.clear();
  }

  String? loadSortMode() => _orderBox.get(_sortModeKey);

  Future<void> saveSortMode(String sortMode) async {
    await _orderBox.put(_sortModeKey, sortMode);
  }

  /// Puts [cards] in the saved order. Cards without a saved position (for
  /// example data from older versions) go at the end.
  List<CreditCard> _inSavedOrder(List<CreditCard> cards) {
    final byId = {for (final card in cards) card.id: card};
    final ordered = <CreditCard>[];
    for (final id in _loadCardIds()) {
      final card = byId.remove(id);
      if (card != null) ordered.add(card);
    }
    ordered.addAll(byId.values);
    return ordered;
  }

  List<String> _loadCardIds() {
    final raw = _orderBox.get(_cardIdsKey);
    if (raw == null) return [];
    try {
      return List<String>.from(jsonDecode(raw) as List);
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveCardIds(List<String> ids) async {
    await _orderBox.put(_cardIdsKey, jsonEncode(ids));
  }
}
