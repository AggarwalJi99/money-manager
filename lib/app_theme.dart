import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

class FinTrackTheme {
  static ThemeData dark() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: const Color(0xFF0B0C10),
      colorScheme: const ColorScheme.dark(
        primary: Color(0xFF8B5CF6),
        secondary: Color(0xFFA78BFA),
        surface: Color(0xFF1B1D22),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: const CardThemeData(
        color: Color(0xFF1B1D22),
        elevation: 0,
        margin: EdgeInsets.zero,
      ),
    );
  }

  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF8B5CF6),
        brightness: Brightness.light,
      ),
      appBarTheme: const AppBarTheme(
        elevation: 0,
      ),
    );
  }
}

class FTColors {
  static const bg = Color(0xFF0B0C10);
  static const indigo = Color(0xFF8B5CF6);
  static const violet = Color(0xFF9B5DE5);
  static const income = Color(0xFF34D399);
  static const expense = Color(0xFFFF6B6B);
  static const warn = Color(0xFFFBBF24);
  static const info = Color(0xFF60A5FA);
}

BoxDecoration glassRowDecoration([double radius = 16]) {
  return BoxDecoration(
    color: const Color(0xFF1B1D22).withValues(alpha: 0.55),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Colors.white.withValues(alpha: 0.08),
        Colors.white.withValues(alpha: 0.03),
      ],
    ),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
  );
}

class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final bool blur;
  final VoidCallback? onTap;

  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.borderRadius = const BorderRadius.all(Radius.circular(22)),
    this.blur = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final box = CustomPaint(
      foregroundPainter: _RingPainter(borderRadius, [
        Colors.white.withValues(alpha: 0.30),
        Colors.white.withValues(alpha: 0.05),
        Colors.white.withValues(alpha: 0.12),
      ]),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: const Color(0xFF1B1D22).withValues(alpha: 0.45),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.10),
              Colors.white.withValues(alpha: 0.03),
            ],
          ),
          borderRadius: borderRadius,
        ),
        child: child,
      ),
    );
    final card = ClipRRect(
      borderRadius: borderRadius,
      child: blur
          ? BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: box,
            )
          : box,
    );
    if (onTap == null) return card;
    return GestureDetector(onTap: onTap, child: card);
  }
}

class AuroraScaffold extends StatelessWidget {
  final PreferredSizeWidget? appBar;
  final Widget? body;
  final Widget? floatingActionButton;
  final Widget? bottomNavigationBar;
  final bool extendBody;

  const AuroraScaffold({
    super.key,
    this.appBar,
    this.body,
    this.floatingActionButton,
    this.bottomNavigationBar,
    this.extendBody = false,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF12102B),
                Color(0xFF0B0C10),
                Color(0xFF0F0D1A),
              ],
              stops: [0.0, 0.5, 1.0],
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0.7, -0.95),
              radius: 1.0,
              colors: [Color(0x248B5CF6), Color(0x008B5CF6)],
            ),
          ),
        ),
        Scaffold(
          backgroundColor: Colors.transparent,
          appBar: appBar,
          body: body,
          floatingActionButton: floatingActionButton,
          bottomNavigationBar: bottomNavigationBar,
          extendBody: extendBody,
        ),
      ],
    );
  }
}

class GlassNavBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;

  const GlassNavBar({super.key, required this.index, required this.onChanged});

  static const _labels = [
    'Home',
    'Transactions',
    'Bills',
    'Reports',
    'Settings',
  ];
  static const _icons = [
    Icons.home_outlined,
    Icons.swap_horiz_outlined,
    Icons.receipt_long_outlined,
    Icons.insights_outlined,
    Icons.settings_outlined,
  ];
  static const _activeIcons = [
    Icons.home_rounded,
    Icons.swap_horiz_rounded,
    Icons.receipt_long_rounded,
    Icons.insights_rounded,
    Icons.settings_rounded,
  ];

  Widget _item(int i) {
    final active = i == index;
    return Semantics(
      button: true,
      selected: active,
      label: _labels[i],
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (!active) HapticFeedback.selectionClick();
          onChanged(i);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: active ? 0 : 0.045),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: Colors.white.withValues(alpha: active ? 0 : 0.07),
              ),
            ),
            child: Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: active ? 1.0 : 0.0),
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOut,
                builder: (context, t, _) => Icon(
                  active ? _activeIcons[i] : _icons[i],
                  size: 23 + 3 * t,
                  color: Color.lerp(Colors.white54, Colors.white, t),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _glowTile() {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            FTColors.indigo.withValues(alpha: 0.60),
            FTColors.indigo.withValues(alpha: 0.18),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        boxShadow: [
          BoxShadow(
            color: FTColors.indigo.withValues(alpha: 0.45),
            blurRadius: 22,
            spreadRadius: -2,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(34),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                child: CustomPaint(
                  foregroundPainter: _RingPainter(
                    BorderRadius.circular(34),
                    [
                      Colors.white.withValues(alpha: 0.32),
                      Colors.white.withValues(alpha: 0.05),
                      FTColors.indigo.withValues(alpha: 0.35),
                    ],
                  ),
                  child: Container(
                    height: 72,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          const Color(0xFF1B1836).withValues(alpha: 0.78),
                          const Color(0xFF0D0C18).withValues(alpha: 0.88),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(34),
                    ),
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final slot = box.maxWidth / _labels.length;
                        return Stack(
                          children: [
                            AnimatedPositioned(
                              duration: const Duration(milliseconds: 340),
                              curve: Curves.easeOutCubic,
                              left: index * slot + 6,
                              top: 8,
                              width: slot - 12,
                              height: 56,
                              child: _glowTile(),
                            ),
                            Positioned.fill(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (var i = 0; i < _labels.length; i++)
                                    Expanded(child: _item(i)),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class GlowFab extends StatelessWidget {
  final VoidCallback onPressed;
  final Widget child;

  const GlowFab({super.key, required this.onPressed, required this.child});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Add',
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFA78BFA), Color(0xFF7C3AED)],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: 0.28)),
          boxShadow: [
            BoxShadow(
              color: FTColors.indigo.withValues(alpha: 0.5),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () {
              HapticFeedback.lightImpact();
              onPressed();
            },
            child: IconTheme(
              data: const IconThemeData(color: Colors.white, size: 28),
              child: Center(child: child),
            ),
          ),
        ),
      ),
    );
  }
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
  bool shouldRepaint(covariant _RingPainter old) => true;
}

class GlassCircle extends StatelessWidget {
  final double size;
  final Color glow;
  final Widget child;

  const GlassCircle({
    super.key,
    required this.size,
    required this.glow,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: glow.withValues(alpha: 0.30),
            blurRadius: size * 0.5,
            spreadRadius: -size * 0.1,
          ),
        ],
      ),
      child: CustomPaint(
        foregroundPainter: _RingPainter(
          BorderRadius.circular(size / 2),
          [
            Colors.white.withValues(alpha: 0.38),
            Colors.white.withValues(alpha: 0.04),
            glow.withValues(alpha: 0.45),
          ],
        ),
        child: ClipOval(
          child: Stack(
            alignment: Alignment.center,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(-0.35, -0.5),
                    radius: 1.15,
                    colors: [Color(0xFF2B2748), Color(0xFF0C0B15)],
                  ),
                ),
                child: SizedBox.expand(),
              ),
              Positioned(
                top: 0,
                left: size * 0.15,
                right: size * 0.15,
                height: size * 0.4,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.vertical(
                      bottom: Radius.circular(size),
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withValues(alpha: 0.12),
                        Colors.white.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
