import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../models/credit_card.dart';
import '../services/storage_service.dart';
import '../services/widget_service.dart';
import '../services/notification_service.dart';

enum SortMode { urgency, custom }

class CardState {
  final List<CreditCard> cards;
  final SortMode sortMode;

  CardState({
    required this.cards,
    this.sortMode = SortMode.urgency,
  });

  /// Cards in the order they are shown: by urgency, or in the user's order.
  List<CreditCard> get displayedCards {
    final list = List<CreditCard>.of(cards);
    if (sortMode == SortMode.urgency) {
      list.sort((a, b) => a.daysRemaining.compareTo(b.daysRemaining));
    }
    return list;
  }

  /// Returns [displayedCards] with the card at [oldIndex] moved to [newIndex].
  List<CreditCard> moveCard(int oldIndex, int newIndex) {
    final reordered = displayedCards;
    reordered.insert(newIndex, reordered.removeAt(oldIndex));
    return reordered;
  }

  CardState copyWith({
    List<CreditCard>? cards,
    SortMode? sortMode,
  }) {
    return CardState(
      cards: cards ?? this.cards,
      sortMode: sortMode ?? this.sortMode,
    );
  }
}

class CardNotifier extends Notifier<CardState> {
  late final StorageService _storageService;
  final _uuid = const Uuid();

  @override
  CardState build() {
    _storageService = ref.watch(storageServiceProvider);
    final loaded = _storageService.loadCards();
    return CardState(
      cards: loaded,
      sortMode: _loadSortMode(),
    );
  }

  SortMode _loadSortMode() {
    final saved = _storageService.loadSortMode();
    return SortMode.values.firstWhere(
      (mode) => mode.name == saved,
      orElse: () => SortMode.urgency,
    );
  }

  void reloadCards() {
    final loaded = _storageService.loadCards();
    state = state.copyWith(cards: loaded);
    _syncExternalServices(loaded);
  }

  Future<CreditCard> addCard({
    String? id,
    required String cardName,
    String? lastFourDigits,
    required DateTime lastTransactionDate,
    int colorIndex = 0,
    String? bankName,
    String? cardType,
    String network = 'Visa',
    String expiryMonth = '12',
    String expiryYear = '28',
    int deactivationPeriodDays = 365,
  }) async {
    final newCard = CreditCard(
      id: id ?? _uuid.v4(),
      cardName: cardName,
      lastFourDigits: lastFourDigits,
      lastTransactionDate: lastTransactionDate,
      colorIndex: colorIndex,
      bankName: bankName,
      cardType: cardType ?? 'Credit Card',
      network: network,
      expiryMonth: expiryMonth,
      expiryYear: expiryYear,
      deactivationPeriodDays: deactivationPeriodDays,
    );

    await _storageService.saveCard(newCard);
    final updatedList = _storageService.loadCards();
    state = state.copyWith(cards: updatedList);
    _syncExternalServices(updatedList);
    return newCard;
  }

  Future<void> updateCard(CreditCard card) async {
    await _storageService.saveCard(card);
    final updatedList = _storageService.loadCards();
    state = state.copyWith(cards: updatedList);
    _syncExternalServices(updatedList);
  }

  Future<void> markUsedToday(String cardId) async {
    final index = state.cards.indexWhere((c) => c.id == cardId);
    if (index != -1) {
      final updatedCard = state.cards[index].copyWith(
        lastTransactionDate: DateTime.now(),
      );
      await updateCard(updatedCard);
    }
  }

  Future<void> updateTransactionDate(String cardId, DateTime newDate) async {
    final index = state.cards.indexWhere((c) => c.id == cardId);
    if (index != -1) {
      final updatedCard = state.cards[index].copyWith(
        lastTransactionDate: newDate,
      );
      await updateCard(updatedCard);
    }
  }

  Future<void> deleteCard(String cardId) async {
    await _storageService.deleteCard(cardId);
    final updatedList = _storageService.loadCards();
    state = state.copyWith(cards: updatedList);
    _syncExternalServices(updatedList);
  }

  /// Rebuilds the state so day counts are recalculated for today's date.
  void refreshDayCounts() {
    state = state.copyWith();
  }

  /// [newIndex] comes from onReorderItem, which already accounts for the
  /// removed item, so it is used as is.
  Future<void> reorderCards(int oldIndex, int newIndex) async {
    final reordered = state.moveCard(oldIndex, newIndex);
    state = state.copyWith(cards: reordered, sortMode: SortMode.custom);
    await _storageService.saveCardOrder(reordered);
    await _storageService.saveSortMode(SortMode.custom.name);
    _syncExternalServices(reordered);
  }

  Future<void> toggleSortMode() async {
    final nextMode = state.sortMode == SortMode.urgency
        ? SortMode.custom
        : SortMode.urgency;
    state = state.copyWith(sortMode: nextMode);
    await _storageService.saveSortMode(nextMode.name);
  }

  void _syncExternalServices(List<CreditCard> cards) {
    WidgetService.updateHomeWidget(cards);
    NotificationService.syncCardNotifications(cards);
  }
}

final storageServiceProvider = Provider<StorageService>((ref) {
  return StorageService();
});

final cardNotifierProvider =
    NotifierProvider<CardNotifier, CardState>(CardNotifier.new);
