import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

/// FinTrack bottom navigation bar: liquid glass pill + clipped spotlight cone.
///
/// Keeps the exact 4 tabs (Home, Transactions, Bills, Reports) plus the
/// raised center `+` button with unchanged tap target and behavior.
///
/// Upgrade 5 (spotlight clip fix): The spotlight glow and top beam are
/// clipped strictly to the dock capsule's BorderRadius via the capsule's
/// ClipRRect (NOT wrapping the outer Stack), so outer tabs curve smoothly
/// while the raised `+` FAB floats cleanly above untouched.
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
  int? _activeSlot(int tabIndex) {
    switch (tabIndex) {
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

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
  }

  @override
  void didUpdateWidget(covariant GlassNavBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index != oldWidget.index) {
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
            animation: _pulse,
            builder: (context, _) {
              final pulseT = active
                  ? Curves.easeOutCubic.transform(_pulse.value)
                  : 0.0;
              final scale = active ? 1.0 + (1.0 - pulseT) * 0.06 : 1.0;
              return Transform.scale(
                scale: scale,
                child: Icon(
                  active
                      ? GlassNavBar._activeIcons[tabIdx]
                      : GlassNavBar._icons[tabIdx],
                  size: active ? 25 : 23,
                  color: Color.lerp(
                    foreground.withValues(alpha: 0.56),
                    isDark ? Colors.white : accent,
                    active ? 1.0 : 0.0,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final foreground = theme.colorScheme.onSurface;
    final activeSlot = widget._activeSlot(widget.index);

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
                final dockRadius = BorderRadius.circular(34);

                return SizedBox(
                  height: 94,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // --- DOCK CAPSULE (strictly clipped to pill corners) ---
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: dockHeight,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: dockRadius,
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
                            borderRadius: dockRadius,
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                              child: CustomPaint(
                                foregroundPainter: _RingPainter(
                                  dockRadius,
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
                                    borderRadius: dockRadius,
                                  ),
                                  child: Stack(
                                    children: [
                                      // Full-width spotlight clipped cleanly to dockRadius.
                                      if (activeSlot != null)
                                        Positioned.fill(
                                          child: IgnorePointer(
                                            child: CustomPaint(
                                              painter: _SpotlightPainter(
                                                centerX:
                                                    activeSlot * slot + slot / 2,
                                                slotWidth: slot,
                                                accent: accent,
                                                isDark: isDark,
                                              ),
                                            ),
                                          ),
                                        ),
                                      // Liquid glass pill behind active tab.
                                      if (activeSlot != null)
                                        AnimatedPositioned(
                                          duration: const Duration(
                                            milliseconds: 320,
                                          ),
                                          curve: Curves.easeOutCubic,
                                          left: activeSlot * slot + 5,
                                          top: 7,
                                          width: slot - 10,
                                          height: dockHeight - 14,
                                          child: _LiquidGlassPill(
                                            accent: accent,
                                            isDark: isDark,
                                          ),
                                        ),
                                      // Tab icons on top.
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
                      // --- RAISED CENTER FAB (floats outside the clip) ---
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
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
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
              ? Color.lerp(accent, Colors.white, 0.28)!.withValues(alpha: 0.65)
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
    final glow = accent.withValues(alpha: isDark ? 0.52 : 0.32);

    // Crisp horizontal light notch along the top edge directly over the active tab.
    final notchWidth = slotWidth * 0.54;
    final notchRect = Rect.fromLTWH(
      centerX - notchWidth / 2,
      0,
      notchWidth,
      3.5,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(notchRect, const Radius.circular(2)),
      Paint()
        ..shader = LinearGradient(
          colors: [
            glow.withValues(alpha: 0.15),
            glow.withValues(alpha: 0.95),
            glow.withValues(alpha: 0.15),
          ],
          stops: const [0.0, 0.5, 1.0],
        ).createShader(notchRect),
    );

    // Downward translucent trapezoid light cone onto the active icon.
    final cone = Path()
      ..moveTo(centerX - notchWidth * 0.48, 3.5)
      ..lineTo(centerX + notchWidth * 0.48, 3.5)
      ..lineTo(centerX + slotWidth * 0.48, size.height)
      ..lineTo(centerX - slotWidth * 0.48, size.height)
      ..close();

    canvas.drawPath(
      cone,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            glow.withValues(alpha: isDark ? 0.30 : 0.18),
            glow.withValues(alpha: isDark ? 0.08 : 0.04),
            Colors.transparent,
          ],
          stops: const [0.0, 0.55, 1.0],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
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
