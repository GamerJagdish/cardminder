import 'dart:async';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../models/credit_card.dart';
import '../theme/app_theme.dart';
import 'credit_card/card_network_logo.dart';
import 'credit_card/contactless_waves_widget.dart';
import 'credit_card/emv_chip_widget.dart';
import 'credit_card/flip_3d.dart';

export 'credit_card/card_network_logo.dart';
export 'credit_card/contactless_waves_widget.dart';
export 'credit_card/emv_chip_widget.dart';
export 'credit_card/flip_3d.dart';

class CreditCardView extends StatefulWidget {
  final CreditCard card;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onCardTypeTap;
  final VoidCallback? onDigitsTap;
  final ValueChanged<String>? onNetworkSelected;
  final bool isInteractive;
  final String? heroTag;
  final bool enableTilt;
  final bool isFrosted;
  final double frostedOpacity;

  const CreditCardView({
    super.key,
    required this.card,
    this.onTap,
    this.onLongPress,
    this.onCardTypeTap,
    this.onDigitsTap,
    this.onNetworkSelected,
    this.isInteractive = true,
    this.heroTag,
    this.enableTilt = true,
    this.isFrosted = false,
    this.frostedOpacity = 0.80,
  });

  @override
  State<CreditCardView> createState() => _CreditCardViewState();
}

class _CreditCardViewState extends State<CreditCardView>
    with TickerProviderStateMixin {
  late AnimationController _springController;
  late CurvedAnimation _springCurve;
  final _springTween = Tween<Offset>(begin: Offset.zero, end: Offset.zero);
  late Animation<Offset> _springAnimation;
  late AnimationController _breathingController;
  late CurvedAnimation _breathingCurve;
  late Animation<double> _breathingAnimation;
  Offset _currentOffset = Offset.zero;
  bool _isInteracting = false;
  Timer? _longPressTimer;
  Offset? _pointerDownPosition;
  bool _longPressTriggered = false;

  @override
  void initState() {
    super.initState();
    _springController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _springCurve = CurvedAnimation(
      parent: _springController,
      curve: Curves.easeOutCubic,
    );
    _springAnimation = _springTween.animate(_springCurve)
      ..addListener(() {
        setState(() {
          _currentOffset = _springAnimation.value;
        });
      });

    _breathingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );
    _breathingCurve = CurvedAnimation(
      parent: _breathingController,
      curve: Curves.easeInOutSine,
    );
    _breathingAnimation =
        Tween<double>(begin: 0.0, end: 1.0).animate(_breathingCurve);

    if (_isUrgent(widget.card)) {
      _breathingController.repeat(reverse: true);
    }
  }

  bool _isUrgent(CreditCard card) =>
      card.status == UrgencyStatus.critical ||
      card.status == UrgencyStatus.expired;

  @override
  void didUpdateWidget(CreditCardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.card.id != widget.card.id ||
        (!widget.enableTilt && oldWidget.enableTilt)) {
      _resetTiltImmediately();
    }
    if (_isUrgent(widget.card)) {
      if (!_breathingController.isAnimating) {
        _breathingController.repeat(reverse: true);
      }
    } else {
      if (_breathingController.isAnimating) {
        _breathingController.stop();
        _breathingController.reset();
      }
    }
  }

  @override
  void deactivate() {
    _resetTiltImmediately();
    super.deactivate();
  }

  @override
  void dispose() {
    _longPressTimer?.cancel();
    _springCurve.dispose();
    _springController.dispose();
    _breathingCurve.dispose();
    _breathingController.dispose();
    super.dispose();
  }

  void _resetTiltImmediately() {
    if (_currentOffset != Offset.zero || _isInteracting) {
      _springController.stop();
      _currentOffset = Offset.zero;
      _isInteracting = false;
    }
  }

  void _updateTilt(Offset globalPosition) {
    final box = context.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      final local = box.globalToLocal(globalPosition);
      final normX =
          ((local.dx - box.size.width / 2) / (box.size.width / 2)).clamp(-1.0, 1.0);
      final normY = ((local.dy - box.size.height / 2) / (box.size.height / 2))
          .clamp(-1.0, 1.0);
      setState(() {
        _currentOffset = Offset(normX, normY);
        _isInteracting = true;
      });
    }
  }

  void _releaseTilt() {
    if (_currentOffset == Offset.zero && !_isInteracting) return;
    _isInteracting = false;
    if (!widget.enableTilt) {
      _resetTiltImmediately();
      return;
    }
    _springTween.begin = _currentOffset;
    _springController.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.card;
    final onTap = widget.onTap;
    final onCardTypeTap = widget.onCardTypeTap;
    final onDigitsTap = widget.onDigitsTap;
    final onNetworkSelected = widget.onNetworkSelected;
    final isInteractive = widget.isInteractive;
    final heroTag = widget.heroTag;
    final colors = AppTheme.getCardColors(card.colorIndex);
    final displayName = card.cardName.isEmpty ? 'Card Nickname' : card.cardName;
    final digits = (card.lastFourDigits == null || card.lastFourDigits!.isEmpty)
        ? '0001'
        : card.lastFourDigits!;

    // Dynamic contrast coloring based on background luminance
    final isLightBg = colors.first.computeLuminance() > 0.45;
    final textColor = isLightBg ? AppTheme.primaryNavy : AppTheme.surfaceWhite;
    final textMuted = isLightBg
        ? AppTheme.slate700
        : AppTheme.surfaceWhite.withValues(alpha: 0.70);
    final textSubtle = isLightBg
        ? AppTheme.slate600
        : AppTheme.surfaceWhite.withValues(alpha: 0.60);
    final badgeBg = isLightBg
        ? AppTheme.pureBlack.withValues(alpha: 0.08)
        : AppTheme.surfaceWhite.withValues(alpha: 0.18);
    final badgeBorder = isLightBg
        ? AppTheme.pureBlack.withValues(alpha: 0.26)
        : AppTheme.surfaceWhite.withValues(alpha: 0.38);
    final ambientCircleColor = isLightBg
        ? AppTheme.pureBlack.withValues(alpha: 0.04)
        : AppTheme.surfaceWhite.withValues(alpha: 0.08);

    final isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    final isUrgent = _isUrgent(card);

    final stackChildren = <Widget>[
              // Top Right ambient circle overlay
              Positioned(
                right: -40,
                top: -40,
                child: Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ambientCircleColor,
                  ),
                ),
              ),

              // Bottom Left ambient circle overlay
              Positioned(
                left: -30,
                bottom: -30,
                child: Container(
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: ambientCircleColor,
                  ),
                ),
              ),

              // Card Content Padding
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 24.0, vertical: 22.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Top Row: Card Nickname (Decoupled from Network Logo)
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Flip3DText(
                              text: displayName,
                              axis: FlipAxis.vertical,
                              alignment: Alignment.centerLeft,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: textColor,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: onNetworkSelected != null ? 90 : 85),
                      ],
                    ),

                    // Authentic Metallic EMV Chip & Contactless Waves
                    Row(
                      children: [
                        const EmvChipWidget(),
                        const SizedBox(width: 10),
                        ContactlessWavesWidget(
                          color: textColor.withValues(alpha: 0.72),
                        ),
                      ],
                    ),

                    // Masked Digits + Last 4 Digits
                    GestureDetector(
                      onTap: onDigitsTap,
                      child: Container(
                        padding: onDigitsTap != null
                            ? const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2)
                            : EdgeInsets.zero,
                        decoration: onDigitsTap != null
                            ? BoxDecoration(
                                color: badgeBg,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                    color: badgeBorder, width: 0.8),
                              )
                            : null,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '• • • •  • • • •  • • • •  ',
                                style: TextStyle(
                                  color: textMuted,
                                  fontSize: 13,
                                  letterSpacing: 1.5,
                                ),
                              ),
                              Flip3DText(
                                text: digits,
                                axis: FlipAxis.vertical,
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.2,
                                ),
                              ),
                              if (onDigitsTap != null) ...[
                                const SizedBox(width: 4),
                                Icon(Icons.edit_outlined,
                                    color: textMuted, size: 13),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),

                    // Bottom Row: EXPIRES & Card Type
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'EXPIRES',
                              style: TextStyle(
                                color: textSubtle,
                                fontSize: 9,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Flip3DText(
                              text: card.expiryDateString,
                              axis: FlipAxis.vertical,
                              style: TextStyle(
                                color: textColor,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),

                        GestureDetector(
                          onTap: onCardTypeTap,
                          child: AnimatedSize(
                            duration: const Duration(milliseconds: 200),
                            curve: Curves.easeInOutCubic,
                            child: Container(
                              padding: onCardTypeTap != null
                                  ? const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4)
                                  : EdgeInsets.zero,
                              decoration: onCardTypeTap != null
                                  ? BoxDecoration(
                                      color: badgeBg,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                          color: badgeBorder, width: 0.8),
                                    )
                                  : null,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flip3DText(
                                    text: card.cardType.toUpperCase(),
                                    axis: FlipAxis.horizontal,
                                    style: TextStyle(
                                      color: textColor,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                  if (onCardTypeTap != null) ...[
                                    const SizedBox(width: 4),
                                    Icon(Icons.sync_alt_rounded,
                                        color: textMuted, size: 12),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Top-Right Card Network Logo Overlay (Decoupled from Column layout)
              Positioned(
                top: onNetworkSelected != null ? 10 : 16,
                right: onNetworkSelected != null ? 12 : 20,
                child: onNetworkSelected != null
                    ? PopupMenuButton<String>(
                        onSelected: onNetworkSelected,
                        offset: const Offset(0, 44),
                        padding: EdgeInsets.zero,
                        elevation: 4,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        color: isDarkTheme
                            ? const Color(0xFF1E2430)
                            : const Color(0xFFF1F5F9),
                        surfaceTintColor: Colors.transparent,
                        tooltip: 'Select Network',
                        itemBuilder: (context) {
                          final selectedColor =
                              context.colors.buttonPrimaryBg;
                          final itemTextColor =
                              Theme.of(context).colorScheme.onSurface;
                          final dropdownBgColor = isDarkTheme
                              ? const Color(0xFF1E2430)
                              : const Color(0xFFF1F5F9);

                          return [
                            'Visa',
                            'Mastercard',
                            'RuPay',
                            'Amex',
                            'Discover',
                          ].map((net) {
                            final isSelected = card.network.toLowerCase() ==
                                net.toLowerCase();
                            return PopupMenuItem<String>(
                              value: net,
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 52,
                                    height: 28,
                                    child: Center(
                                      child: CardNetworkLogo(
                                        network: net,
                                        height: 24,
                                        color: isSelected
                                            ? selectedColor
                                            : itemTextColor,
                                        backgroundColor: dropdownBgColor,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    net,
                                    style: TextStyle(
                                      fontWeight: isSelected
                                          ? FontWeight.bold
                                          : FontWeight.w500,
                                      color: isSelected
                                          ? selectedColor
                                          : itemTextColor,
                                      fontSize: 14,
                                    ),
                                  ),
                                  if (isSelected) ...[
                                    const Spacer(),
                                    Icon(Icons.check_rounded,
                                        size: 18, color: selectedColor),
                                  ],
                                ],
                              ),
                            );
                          }).toList();
                        },
                        child: AnimatedSize(
                          duration: const Duration(milliseconds: 200),
                          curve: Curves.easeInOutCubic,
                          alignment: Alignment.topRight,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 6),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: badgeBorder, width: 0.8),
                            ),
                            child: FlipCardNetworkLogo(
                              network: card.network,
                              color: textColor,
                              backgroundColor: colors.first,
                            ),
                          ),
                        ),
                      )
                    : FlipCardNetworkLogo(
                        network: card.network,
                        color: textColor,
                        backgroundColor: colors.first,
                      ),
              ),
              // Dynamic Holographic Light Sheen Overlay
              Positioned.fill(
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: LinearGradient(
                        begin: Alignment(-_currentOffset.dx * 2.5 - 0.4,
                            -_currentOffset.dy * 2.5 - 0.4),
                        end: Alignment(-_currentOffset.dx * 2.5 + 0.4,
                            -_currentOffset.dy * 2.5 + 0.4),
                        colors: [
                          AppTheme.surfaceWhite.withValues(alpha: 0.0),
                          AppTheme.surfaceWhite.withValues(
                              alpha: _isInteracting ? 0.24 : 0.07),
                          AppTheme.surfaceWhite.withValues(alpha: 0.0),
                        ],
                        stops: const [0.25, 0.5, 0.75],
                      ),
                    ),
                  ),
                ),
              ),
            ];

    final Widget cardBody;
    if (widget.isFrosted) {
      cardBody = ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors
                    .map((c) => c.withValues(alpha: widget.frostedOpacity))
                    .toList(),
              ),
              border: Border.all(
                color: isDarkTheme
                    ? Colors.white.withValues(alpha: 0.18)
                    : (isLightBg
                        ? Colors.black.withValues(alpha: 0.10)
                        : Colors.white.withValues(alpha: 0.22)),
                width: 1.0,
              ),
            ),
            child: Stack(
              children: stackChildren,
            ),
          ),
        ),
      );
    } else {
      cardBody = ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Stack(
          children: stackChildren,
        ),
      );
    }

    final cardWidget = GestureDetector(
      onTap: isInteractive && onTap != null
          ? () {
              if (_longPressTriggered) {
                _longPressTriggered = false;
                return;
              }
              _resetTiltImmediately();
              onTap();
            }
          : null,
      child: AnimatedBuilder(
        animation: _breathingAnimation,
        child: cardBody,
        builder: (context, child) {
          final breath = isUrgent ? _breathingAnimation.value : 0.0;
          final primaryAlpha = (isDarkTheme ? 0.38 : 0.28) +
              (isDarkTheme ? 0.16 : 0.12) * breath;
          final ambientAlpha = (isDarkTheme ? 0.20 : 0.12) +
              (isDarkTheme ? 0.10 : 0.08) * breath;
          final primaryBlur = 22.0 + (2.0 * breath);
          final ambientBlur = 14.0 + (2.0 * breath);

          return Container(
            height: 195,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: widget.isFrosted
                  ? null
                  : LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: colors,
                    ),
              boxShadow: [
                BoxShadow(
                  color: colors.first.withValues(alpha: primaryAlpha),
                  blurRadius: primaryBlur,
                  offset: const Offset(0, 9),
                ),
                BoxShadow(
                  color: colors.first.withValues(alpha: ambientAlpha),
                  blurRadius: ambientBlur,
                  spreadRadius: -2,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: child,
          );
        },
      ),
    );

    final tiltAngleX = -_currentOffset.dy * 0.16;
    final tiltAngleY = _currentOffset.dx * 0.16;
    final tiltMatrix = Matrix4.identity()
      ..setEntry(3, 2, 0.0012)
      ..rotateX(tiltAngleX)
      ..rotateY(tiltAngleY);

    final interactiveCard = Listener(
      onPointerDown: (event) {
        if (widget.onLongPress != null && widget.isInteractive) {
          _longPressTimer?.cancel();
          _pointerDownPosition = event.position;
          _longPressTriggered = false;
          _longPressTimer = Timer(const Duration(milliseconds: 500), () {
            if (mounted && _pointerDownPosition != null && !_longPressTriggered) {
              _longPressTriggered = true;
              HapticFeedback.mediumImpact();
              _resetTiltImmediately();
              widget.onLongPress!();
            }
          });
        }
        if (!widget.enableTilt) return;
        _springController.stop();
        _updateTilt(event.position);
      },
      onPointerMove: (event) {
        if (_pointerDownPosition != null && !_longPressTriggered) {
          final distance = (event.position - _pointerDownPosition!).distance;
          if (distance > 10.0) {
            _longPressTimer?.cancel();
            _longPressTimer = null;
            _pointerDownPosition = null;
          }
        }
        if (!widget.enableTilt) return;
        _updateTilt(event.position);
      },
      onPointerUp: (_) {
        _longPressTimer?.cancel();
        _longPressTimer = null;
        _pointerDownPosition = null;
        _releaseTilt();
      },
      onPointerCancel: (_) {
        _longPressTimer?.cancel();
        _longPressTimer = null;
        _pointerDownPosition = null;
        _releaseTilt();
      },
      child: Transform(
        transform: tiltMatrix,
        alignment: Alignment.center,
        child: cardWidget,
      ),
    );

    if (heroTag != null) {
      return Hero(
        tag: heroTag,
        flightShuttleBuilder: (flightContext, animation, flightDirection,
            fromHeroContext, toHeroContext) {
          return Material(
            type: MaterialType.transparency,
            child: toHeroContext.widget,
          );
        },
        child: Material(
          type: MaterialType.transparency,
          child: interactiveCard,
        ),
      );
    }

    return interactiveCard;
  }
}

