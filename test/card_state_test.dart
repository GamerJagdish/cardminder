import 'package:flutter_test/flutter_test.dart';
import 'package:cardminder/models/credit_card.dart';
import 'package:cardminder/providers/card_provider.dart';

CreditCard _card(String id, {required int daysLeft}) {
  final now = DateTime.now();
  return CreditCard(
    id: id,
    cardName: id,
    lastTransactionDate: DateTime(now.year, now.month, now.day - 365 + daysLeft),
  );
}

List<String> _ids(List<CreditCard> cards) => cards.map((c) => c.id).toList();

void main() {
  group('CardState.moveFilteredCard', () {
    final a = _card('A', daysLeft: 200);
    final b = _card('B', daysLeft: 10);
    final c = _card('C', daysLeft: 150);
    final d = _card('D', daysLeft: 20);

    test('moves a card down by one slot', () {
      final state = CardState(cards: [a, b, c, d], sortMode: SortMode.custom);
      expect(_ids(state.moveFilteredCard(0, 1)), ['B', 'A', 'C', 'D']);
    });

    test('moves a card to the last slot', () {
      final state = CardState(cards: [a, b, c, d], sortMode: SortMode.custom);
      expect(_ids(state.moveFilteredCard(0, 3)), ['B', 'C', 'D', 'A']);
    });

    test('keeps cards hidden by the filter', () {
      final state = CardState(
        cards: [a, b, c, d],
        sortMode: SortMode.custom,
        filter: FilterType.safe,
      );
      expect(_ids(state.filteredCards), ['A', 'C']);
      expect(_ids(state.moveFilteredCard(0, 1)), ['C', 'B', 'A', 'D']);
    });

    test('starts from the urgency order when sorted by urgency', () {
      final state = CardState(cards: [a, b, c, d]);
      expect(_ids(state.filteredCards), ['B', 'D', 'C', 'A']);
      expect(_ids(state.moveFilteredCard(3, 0)), ['A', 'B', 'D', 'C']);
    });
  });
}
