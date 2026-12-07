import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:home_widget/home_widget.dart';
import '../models/credit_card.dart';
import '../providers/card_provider.dart';
import '../services/notification_log_service.dart';
import '../services/notification_service.dart';
import '../services/update_service.dart';
import '../services/widget_service.dart';
import '../utils/page_transitions.dart';
import '../widgets/home/home_bottom_nav_bar.dart';
import '../widgets/home/home_view.dart';
import 'card_details_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with WidgetsBindingObserver {
  int _currentPage = 0;
  int _selectedTab = 0;
  late PageController _pageController;
  late ScrollController _homeScrollController;
  StreamSubscription<Uri?>? _widgetClickSubscription;
  StreamSubscription<String>? _notificationClickSubscription;
  Timer? _deferredTasksTimer;
  Timer? _midnightTimer;
  DateTime _lastRefreshDay = _today();

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      initialPage: _currentPage,
    );
    _homeScrollController = ScrollController();
    _initWidgetLaunchHandling();
    _initNotificationLaunchHandling();
    _initDeferredBackgroundTasks();
    WidgetsBinding.instance.addObserver(this);
    _scheduleMidnightRefresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshIfNewDay();
    }
  }

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  void _scheduleMidnightRefresh() {
    final now = DateTime.now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    _midnightTimer?.cancel();
    _midnightTimer = Timer(nextMidnight.difference(now), () {
      _refreshIfNewDay();
      _scheduleMidnightRefresh();
    });
  }

  /// Day counts, logs and reminders depend on the date, so refresh them
  /// once the app is used on a new day.
  void _refreshIfNewDay() {
    final today = _today();
    if (!mounted || today == _lastRefreshDay) return;
    _lastRefreshDay = today;
    ref.read(cardNotifierProvider.notifier).refreshDayCounts();
    _refreshDateDependentServices();
  }

  /// Updates the notification logs, home screen widget and scheduled
  /// reminders for the current cards.
  Future<void> _refreshDateDependentServices() async {
    try {
      await ref
          .read(notificationLogNotifierProvider.notifier)
          .updateLogsForCards(ref.read(cardNotifierProvider).cards);
    } catch (_) {}

    if (!mounted) return;

    // Read the cards again: they may have changed while the logs updated.
    final cards = ref.read(cardNotifierProvider).cards;
    try {
      await WidgetService.updateHomeWidget(cards);
      await NotificationService.syncCardNotifications(cards);
    } catch (_) {}
  }

  void _initNotificationLaunchHandling() {
    final initialCardId = NotificationService.initialCardLaunchId;
    if (initialCardId != null && initialCardId.isNotEmpty) {
      NotificationService.clearInitialCardLaunchId();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _openCardById(initialCardId);
      });
    }

    _notificationClickSubscription =
        NotificationService.onCardClick.listen((cardId) {
      _openCardById(cardId);
    });
  }

  void _initDeferredBackgroundTasks() {
    // Allow initial frames, layout, and entrance animations to settle
    // smoothly before executing non-urgent background maintenance.
    _deferredTasksTimer = Timer(const Duration(milliseconds: 1200), () async {
      if (!mounted) return;
      await _refreshDateDependentServices();
      if (!mounted) return;

      try {
        await NotificationService.requestPermissions();
        await UpdateService.cleanupOldApks();
      } catch (_) {}
    });
  }

  void _initWidgetLaunchHandling() {
    HomeWidget.initiallyLaunchedFromHomeWidget().then((uri) {
      if (uri != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _handleWidgetLaunchUri(uri);
        });
      }
    });

    _widgetClickSubscription = HomeWidget.widgetClicked.listen((uri) {
      _handleWidgetLaunchUri(uri);
    });
  }

  void _openCardDetails(CreditCard targetCard) {
    _syncSelectedCard(targetCard.id);
    Navigator.of(context).popUntil((route) => route.isFirst);
    Navigator.push<String?>(
      context,
      slideUpRoute(
        CardDetailsScreen(card: targetCard),
      ),
    ).then((closedCardId) {
      _syncSelectedCard(closedCardId);
    });
  }

  void _openCardById(String cardId) {
    if (!mounted) return;
    final cards = ref.read(cardNotifierProvider).cards;
    final targetCard = cards.where((c) => c.id == cardId).firstOrNull;
    if (targetCard != null) {
      final unreadLogs = ref
          .read(notificationLogNotifierProvider)
          .where((l) => l.cardId == cardId && !l.isRead)
          .toList();
      for (final log in unreadLogs) {
        ref
            .read(notificationLogNotifierProvider.notifier)
            .setReadStatus(log.id, true);
      }
      _openCardDetails(targetCard);
    }
  }

  void _handleWidgetLaunchUri(Uri? uri) {
    if (uri == null || !mounted) return;
    final cardId = uri.queryParameters['id'] ??
        (uri.host == 'card' && uri.pathSegments.isNotEmpty
            ? uri.pathSegments.first
            : null);
    final cardName = uri.queryParameters['name'];
    final cardDigits = uri.queryParameters['digits'];

    final cards = ref.read(cardNotifierProvider).cards;
    CreditCard? targetCard;
    if (cardId != null && cardId.isNotEmpty) {
      targetCard = cards.where((c) => c.id == cardId).firstOrNull;
    }
    if (targetCard == null && (cardDigits != null || cardName != null)) {
      targetCard = cards.where((c) {
        if (cardDigits != null &&
            cardDigits.isNotEmpty &&
            c.lastFourDigits == cardDigits) {
          return true;
        }
        if (cardName != null &&
            cardName.isNotEmpty &&
            c.cardName.toLowerCase() == cardName.toLowerCase()) {
          return true;
        }
        return false;
      }).firstOrNull;
    }

    if (targetCard != null) {
      _openCardDetails(targetCard);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _deferredTasksTimer?.cancel();
    _midnightTimer?.cancel();
    _widgetClickSubscription?.cancel();
    _notificationClickSubscription?.cancel();
    _pageController.dispose();
    _homeScrollController.dispose();
    super.dispose();
  }

  void _syncSelectedCard(String? closedCardId) {
    if (closedCardId == null || !mounted) return;
    final currentCards = ref.read(cardNotifierProvider).displayedCards;
    final targetIdx = currentCards.indexWhere((c) => c.id == closedCardId);
    if (targetIdx != -1) {
      if (_homeScrollController.hasClients && _homeScrollController.offset > 0) {
        _homeScrollController.jumpTo(0.0);
      }
      setState(() => _currentPage = targetIdx);
      if (_pageController.hasClients) {
        _pageController.jumpToPage(targetIdx);
      }
    }
  }

  void _onCardAdded(String cardId) {
    if (_homeScrollController.hasClients && _homeScrollController.offset > 0) {
      _homeScrollController.jumpTo(0.0);
    }
    HapticFeedback.mediumImpact();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      extendBody: true,
      resizeToAvoidBottomInset: false,
      body: IndexedStack(
        index: _selectedTab,
        children: [
          HomeView(
            scrollController: _homeScrollController,
            pageController: _pageController,
            isInteractive: true,
            showBottomNavBar: false,
            isActive: _selectedTab == 0,
            onCardAdded: _onCardAdded,
          ),
          const SettingsScreen(),
        ],
      ),
      // Custom Floating Bottom Navigation Bar (Mathematically Centered 3-Column Grid)
      bottomNavigationBar: RepaintBoundary(
        child: HomeBottomNavBar(
          selectedTab: _selectedTab,
          onTabSelected: (tab) => setState(() => _selectedTab = tab),
          onHomeReselected: () {
            if (_homeScrollController.hasClients &&
                _homeScrollController.offset > 0) {
              _homeScrollController.animateTo(
                0.0,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
              );
            }
          },
          onCardAdded: _onCardAdded,
        ),
      ),
    );
  }
}
