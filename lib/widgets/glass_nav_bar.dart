import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

/// FinTrack bottom navigation bar: liquid glass pill + spotlight cone.
class GlassNavBar extends StatefulWidget {
  final int index;
  final ValueChanged<int> onChanged;
  final VoidCallback onAddPressed;

  const GlassNavBar({
    super.key,
    required this.index,
    required this.onChanged,
    required this.onAddPressed,
  });

  static const _labels = ['Home', 'Transactions', 'Bills', 'Reports'];
  static const _icons = [
    Icons.home_outlined,
    Icons.swap_horiz_outlined,
    Icons.receipt_long_outlined,
    Icons.insights_outlined,
  ];
  static const _activeIcons = [
    Icons.home_rounded,
    Icons.swap_horiz_rounded,
    Icons.receipt_long_rounded,
    Icons.insights_rounded,
  ];

  /// Map tab index -> dock slot (center slot 2 is reserved for the `+` FAB).
  int? _activeSlot(int index) {
    switch (index) {
      case 0:
        return 0;
      case 1:
        return 1;
      case 2:
        return 3;
      case 3:
        return 4;
      default:
        return null;
    }
  }

  @override
  State<GlassNavBar> createState() => _GlassNavBarState();
}

class _GlassNavBarState extends State<GlassNavBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  late final Animation<double> _iconScale;
  int? _lastSlot;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _iconScale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.2)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
        weight: 45,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.2, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOutCubic)),
        weight: 55,
      ),
    ]).animate(_pulse);
    _lastSlot = _slotFor(widget.index);
  }

  int? _slotFor(int index) => widget._activeSlot(index);

  @override
  void didUpdateWidget(covariant GlassNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    final slot = _slotFor(widget.index);
    if (slot != _lastSlot) {
      _lastSlot = slot;
      _pulse.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  Widget _dockItem(BuildContext context, int tabIdx) {
    final active = tabIdx == widget.index;
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    final foreground = theme.colorScheme.onSurface;

    return Semantics(
      button: true,
      selected: active,
      label: GlassNavBar._labels[tabIdx],
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (!active) {
            HapticFeedback.selectionClick();
          }
          widget.onChanged(tabIdx);
        },
        child: Center(
          child: AnimatedBuilder(
            animation: _iconScale,
            builder: (context, child) => Transform.scale(
              scale: active ? _iconScale.value : 1.0,
              child: child,
            ),
            child: Icon(
              active
                  ? GlassNavBar._activeIcons[tabIdx]
                  : GlassNavBar._icons[tabIdx],
              size: 23,
              color: Color.lerp(
                foreground.withValues(alpha: 0.56),
                isDark ? Colors.white : accent,
                active ? 1.0 : 0.0,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _spotlight(BuildContext context, double slotWidth) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;

    return CustomPaint(
      size: const Size.fromHeight(70),
      painter: _SpotlightPainter(
        centerX: slotWidth / 2,
        slotWidth: slotWidth,
        accent: accent,
        isDark: isDark,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final foreground = theme.colorScheme.onSurface;
    final activeSlot = _slotFor(widget.index);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: LayoutBuilder(
              builder: (context, box) {
                final slot = box.maxWidth / 5;
                const fabSize = 60.0;
                const dockHeight = 70.0;

                return SizedBox(
                  height: 94,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Dock capsule.
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: dockHeight,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(34),
                            boxShadow: [
                              BoxShadow(
                                color: isDark
                                    ? Colors.black.withValues(alpha: 0.45)
                                    : const Color(0xFF2B224A)
                                        .withValues(alpha: 0.12),
                                blurRadius: 24,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(34),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                              child: CustomPaint(
                                foregroundPainter: _RingPainter(
                                  BorderRadius.circular(34),
                                  [
                                    isDark
                                        ? Colors.white.withValues(alpha: 0.24)
                                        : Colors.white,
                                    foreground.withValues(alpha: 0.05),
                                    accent.withValues(
                                      alpha: isDark ? 0.30 : 0.26,
                                    ),
                                  ],
                                ),
                                child: Container(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: isDark
                                          ? [
                                              const Color(0xFF1C1936)
                                                  .withValues(alpha: 0.84),
                                              const Color(0xFF0D0C18)
                                                  .withValues(alpha: 0.92),
                                            ]
                                          : [
                                              Colors.white
                                                  .withValues(alpha: 0.92),
                                              const Color(0xFFF3EFFB)
                                                  .withValues(alpha: 0.96),
                                            ],
                                    ),
                                    borderRadius: BorderRadius.circular(34),
                                  ),
                                  child: Stack(
                                    children: [
                                      // Liquid glass pill behind active tab.
                                      if (activeSlot != null)
                                        AnimatedPositioned(
                                          duration: const Duration(
                                            milliseconds: 360,
                                          ),
                                          curve: Curves.easeOutCubic,
                                          left: activeSlot * slot + 5,
                                          top: 7,
                                          width: slot - 10,
                                          height: dockHeight - 14,
                                          child: AnimatedBuilder(
                                            animation: _pulse,
                                            builder: (context, child) {
                                              final wave = math.sin(
                                                _pulse.value * math.pi,
                                              );
                                              return Transform(
                                                alignment: Alignment.center,
                                                transform:
                                                    Matrix4.diagonal3Values(
                                                  1.0 + 0.16 * wave,
                                                  1.0 - 0.10 * wave,
                                                  1.0,
                                                ),
                                                child: child,
                                              );
                                            },
                                            child: _LiquidGlassPill(
                                              accent: accent,
                                              isDark: isDark,
                                            ),
                                          ),
                                        ),
                                      // Spotlight cone above active tab.
                                      if (activeSlot != null)
                                        AnimatedPositioned(
                                          duration: const Duration(
                                            milliseconds: 360,
                                          ),
                                          curve: Curves.easeOutCubic,
                                          left: activeSlot * slot + 5,
                                          top: 0,
                                          width: slot - 10,
                                          child: _spotlight(
                                            context,
                                            slot - 10,
                                          ),
                                        ),
                                      Positioned.fill(
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Expanded(
                                              child: _dockItem(context, 0),
                                            ),
                                            Expanded(
                                              child: _dockItem(context, 1),
                                            ),
                                            const Expanded(
                                              child: SizedBox.shrink(),
                                            ),
                                            Expanded(
                                              child: _dockItem(context, 2),
                                            ),
                                            Expanded(
                                              child: _dockItem(context, 3),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Raised center `+` button.
                      Positioned(
                        top: 0,
                        left: (box.maxWidth - fabSize) / 2,
                        width: fabSize,
                        height: fabSize,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                Color.lerp(accent, Colors.white, 0.24)!,
                                accent,
                                Color.lerp(accent, Colors.black, 0.16)!,
                              ],
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(
                                alpha: isDark ? 0.35 : 0.92,
                              ),
                              width: 2.2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: accent.withValues(
                                  alpha: isDark ? 0.56 : 0.38,
                                ),
                                blurRadius: 20,
                                spreadRadius: 1,
                                offset: const Offset(0, 6),
                              ),
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.18),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () {
                                HapticFeedback.lightImpact();
                                widget.onAddPressed();
                              },
                              child: const Center(
                                child: Icon(
                                  Icons.add_rounded,
                                  color: Colors.white,
                                  size: 30,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _LiquidGlassPill extends StatelessWidget {
  final Color accent;
  final bool isDark;

  const _LiquidGlassPill({
    required this.accent,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? [
                  accent.withValues(alpha: 0.44),
                  accent.withValues(alpha: 0.16),
                ]
              : [
                  accent.withValues(alpha: 0.22),
                  accent.withValues(alpha: 0.09),
                ],
        ),
        border: Border.all(
          color: isDark
              ? Color.lerp(accent, Colors.white, 0.28)!
                  .withValues(alpha: 0.65)
              : accent.withValues(alpha: 0.48),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: isDark ? 0.46 : 0.20),
            blurRadius: 18,
            spreadRadius: -2,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  final double centerX;
  final double slotWidth;
  final Color accent;
  final bool isDark;

  const _SpotlightPainter({
    required this.centerX,
    required this.slotWidth,
    required this.accent,
    required this.isDark,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final glow = accent.withValues(alpha: isDark ? 0.5 : 0.3);

    final notchRect =
        Rect.fromLTWH(centerX - slotWidth / 2 + 4, 0, slotWidth - 8, 4);
    canvas.drawRRect(
      RRect.fromRectAndRadius(notchRect, const Radius.circular(2)),
      Paint()
        ..shader = LinearGradient(
          colors: [
            glow.withValues(alpha: 0.9),
            glow.withValues(alpha: 0.5),
            glow.withValues(alpha: 0.9),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(notchRect),
    );

    final cone = Path()
      ..moveTo(centerX - slotWidth * 0.35, 4)
      ..lineTo(centerX + slotWidth * 0.35, 4)
      ..lineTo(centerX + slotWidth * 0.55, size.height)
      ..lineTo(centerX - slotWidth * 0.55, size.height)
      ..close();

    canvas.drawPath(
      cone,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            glow.withValues(alpha: 0.35),
            glow.withValues(alpha: 0.08),
            Colors.transparent,
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    canvas.drawArc(
      Rect.fromLTWH(centerX - slotWidth * 0.45, 0, slotWidth * 0.9, 10),
      3.14159,
      3.14159,
      false,
      Paint()
        ..color = glow.withValues(alpha: 0.25)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
  }

  @override
  bool shouldRepaint(covariant _SpotlightPainter old) =>
      old.centerX != centerX ||
      old.slotWidth != slotWidth ||
      old.accent != accent ||
      old.isDark != isDark;
}

class _RingPainter extends CustomPainter {
  final BorderRadius radius;
  final List<Color> colors;

  const _RingPainter(this.radius, this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
        stops: const [0.0, 0.55, 1.0],
      ).createShader(rect);
    canvas.drawRRect(radius.toRRect(rect).deflate(0.6), paint);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.radius != radius || !listEquals(old.colors, colors);
}