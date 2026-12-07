import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../models/credit_card.dart';
import '../services/storage_service.dart';
import '../services/widget_service.dart';
import '../services/notification_service.dart';

enum FilterType { all, actionRequired, safe }

enum SortMode { urgency, custom }

class CardState {
  final List<CreditCard> cards;
  final bool isLoading;
  final String searchQuery;
  final FilterType filter;
  final SortMode sortMode;

  CardState({
    required this.cards,
    this.isLoading = false,
    this.searchQuery = '',
    this.filter = FilterType.all,
    this.sortMode = SortMode.urgency,
  });

  List<CreditCard> get filteredCards {
    final list = cards.where((card) {
      // Apply Search Filter
      if (searchQuery.isNotEmpty) {
        final query = searchQuery.toLowerCase();
        final matchesName = card.cardName.toLowerCase().contains(query);
        final matchesDigits = card.lastFourDigits?.contains(query) ?? false;
        final matchesBank = card.bankName?.toLowerCase().contains(query) ?? false;
        if (!matchesName && !matchesDigits && !matchesBank) return false;
      }

      // Apply Urgency Category Filter
      switch (filter) {
        case FilterType.actionRequired:
          return card.daysRemaining <= 30;
        case FilterType.safe:
          return card.daysRemaining > 30;
        case FilterType.all:
          return true;
      }
    }).toList();

    if (sortMode == SortMode.urgency) {
      list.sort(_byUrgency);
    }
    return list;
  }

  /// Returns all cards with the card at [oldIndex] of [filteredCards] moved
  /// to [newIndex]. Cards hidden by the search or filter keep their places.
  List<CreditCard> moveFilteredCard(int oldIndex, int newIndex) {
    final visible = filteredCards;
    final reordered = List<CreditCard>.of(visible);
    reordered.insert(newIndex, reordered.removeAt(oldIndex));

    final base = List<CreditCard>.of(cards);
    if (sortMode == SortMode.urgency) {
      base.sort(_byUrgency);
    }

    final visibleIds = visible.map((card) => card.id).toSet();
    var next = 0;
    return [
      for (final card in base)
        visibleIds.contains(card.id) ? reordered[next++] : card,
    ];
  }

  static int _byUrgency(CreditCard a, CreditCard b) =>
      a.daysRemaining.compareTo(b.daysRemaining);

  int get totalCards => cards.length;
  int get actionRequiredCount => cards.where((c) => c.daysRemaining <= 30).length;
  int get safeCount => cards.where((c) => c.daysRemaining > 30).length;

  CardState copyWith({
    List<CreditCard>? cards,
    bool? isLoading,
    String? searchQuery,
    FilterType? filter,
    SortMode? sortMode,
  }) {
    return CardState(
      cards: cards ?? this.cards,
      isLoading: isLoading ?? this.isLoading,
      searchQuery: searchQuery ?? this.searchQuery,
      filter: filter ?? this.filter,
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
      isLoading: false,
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
    state = state.copyWith(cards: loaded, isLoading: false);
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

  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  void setFilter(FilterType filter) {
    state = state.copyWith(filter: filter);
  }

  /// [newIndex] comes from onReorderItem, which already accounts for the
  /// removed item, so it is used as is.
  Future<void> reorderCards(int oldIndex, int newIndex) async {
    final reordered = state.moveFilteredCard(oldIndex, newIndex);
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
