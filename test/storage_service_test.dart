import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:cardminder/models/credit_card.dart';
import 'package:cardminder/services/storage_service.dart';

CreditCard _card(String id) =>
    CreditCard(id: id, cardName: id, lastTransactionDate: DateTime(2026, 1, 1));

List<String> _ids(List<CreditCard> cards) => cards.map((c) => c.id).toList();

void main() {
  late Directory tempDir;
  late StorageService storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cardminder_storage_test');
    Hive.init(tempDir.path);
    await StorageService.openBoxes();
    storage = StorageService();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await tempDir.delete(recursive: true);
  });

  test('loads cards in the order they were added', () async {
    for (final id in ['c', 'a', 'b']) {
      await storage.saveCard(_card(id));
    }
    expect(_ids(storage.loadCards()), ['c', 'a', 'b']);
  });

  test('keeps a saved custom order after edits and deletes', () async {
    for (final id in ['a', 'b', 'c', 'd']) {
      await storage.saveCard(_card(id));
    }
    await storage.saveCardOrder([_card('d'), _card('b'), _card('a'), _card('c')]);
    await storage.saveCard(_card('b').copyWith(cardName: 'renamed'));
    await storage.deleteCard('a');
    await storage.saveCard(_card('e'));

    expect(_ids(storage.loadCards()), ['d', 'b', 'c', 'e']);
  });

  test('loads cards saved without any order information', () async {
    await Hive.box<String>('cards_box').put('x', '{"id":"x","cardName":"x",'
        '"lastTransactionDate":"2026-01-01T00:00:00.000"}');
    expect(_ids(storage.loadCards()), ['x']);
  });

  test('saves the sort mode', () async {
    expect(storage.loadSortMode(), isNull);
    await storage.saveSortMode('custom');
    expect(storage.loadSortMode(), 'custom');
  });

  test('replaceAllCards keeps only the new cards, in the new order', () async {
    await storage.saveCard(_card('a'));
    await storage.saveCard(_card('b'));

    await storage.replaceAllCards([
      _card('c'),
      _card('b').copyWith(cardName: 'New B'),
    ]);

    final cards = storage.loadCards();
    expect(_ids(cards), ['c', 'b']);
    expect(cards.last.cardName, 'New B');
  });

  test('keeps the order of cards saved before the order existed', () async {
    final box = Hive.box<String>('cards_box');
    for (final id in ['a', 'b', 'c']) {
      await box.put(id, '{"id":"$id","cardName":"$id",'
          '"lastTransactionDate":"2026-01-01T00:00:00.000"}');
    }

    await storage.saveCard(_card('c').copyWith(cardName: 'edited'));

    expect(_ids(storage.loadCards()), ['a', 'b', 'c']);
  });
}
