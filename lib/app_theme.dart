import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback;

class FinTrackTheme {
  static ThemeData dark({Color accent = const Color(0xFF8B5CF6)}) {
    const background = Color(0xFF090A12);
    const surface = Color(0xFF151625);
    const foreground = Color(0xFFF4F2FF);
    const muted = Color(0xFFA5A5BC);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.dark(
        primary: accent,
        secondary: accent,
        surface: surface,
        onSurface: foreground,
        onSurfaceVariant: muted,
        outline: const Color(0xFF34344B),
        surfaceContainerHighest: const Color(0xFF222238),
      ),
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          color: foreground,
          fontSize: 34,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.2,
        ),
        headlineMedium: TextStyle(
          color: foreground,
          fontSize: 25,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
        ),
        titleLarge: TextStyle(
          color: foreground,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleMedium: TextStyle(
          color: foreground,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(color: foreground, fontSize: 15),
        bodyMedium: TextStyle(color: muted, fontSize: 14),
        bodySmall: TextStyle(color: muted, fontSize: 12),
        labelLarge: TextStyle(
          color: foreground,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: const CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF111220),
        labelStyle: const TextStyle(color: muted),
        hintStyle: const TextStyle(color: Color(0xFF77788F)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFF34344B)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFF34344B)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        titleTextStyle: const TextStyle(
          color: foreground,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: const Color(0xFF222238),
        contentTextStyle: const TextStyle(color: foreground, fontSize: 14),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(color: foreground, fontSize: 14),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFF303047),
        thickness: 1,
      ),
    );
  }

  static ThemeData light({Color accent = const Color(0xFF8B5CF6)}) {
    const background = Color(0xFFF3F0FA);
    const surface = Color(0xFFFFFEFF);
    const foreground = Color(0xFF1D1A30);
    const muted = Color(0xFF5F5D78);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: background,
      colorScheme:
          ColorScheme.fromSeed(
            seedColor: accent,
            brightness: Brightness.light,
            surface: surface,
          ).copyWith(
            primary: accent,
            secondary: accent,
            surface: surface,
            onSurface: foreground,
            onSurfaceVariant: muted,
            outline: const Color(0xFFD6D0E8),
            surfaceContainerHighest: const Color(0xFFEBE7F6),
          ),
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          color: foreground,
          fontSize: 34,
          fontWeight: FontWeight.w800,
          letterSpacing: -1.2,
        ),
        headlineMedium: TextStyle(
          color: foreground,
          fontSize: 25,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
        ),
        titleLarge: TextStyle(
          color: foreground,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleMedium: TextStyle(
          color: foreground,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: TextStyle(color: foreground, fontSize: 15),
        bodyMedium: TextStyle(color: muted, fontSize: 14),
        bodySmall: TextStyle(color: muted, fontSize: 12),
        labelLarge: TextStyle(
          color: foreground,
          fontSize: 13,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.3,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: const CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFFF3F0FA),
        labelStyle: const TextStyle(color: muted),
        hintStyle: const TextStyle(color: Color(0xFF817E98)),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFD6D0E8)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: Color(0xFFD6D0E8)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        titleTextStyle: const TextStyle(
          color: foreground,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: const Color(0xFF282240),
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(color: foreground, fontSize: 14),
      ),
      dividerTheme: const DividerThemeData(
        color: Color(0xFFE0DAEE),
        thickness: 1,
      ),
    );
  }
}

class FTColors {
  static const bg = Color(0xFF090A12);
  static const indigo = Color(0xFF8B5CF6);
  static const violet = Color(0xFFA78BFA);
  static const income = Color(0xFF34D399);
  static const expense = Color(0xFFFF6B78);
  static const warn = Color(0xFFF5B942);
  static const info = Color(0xFF60A5FA);
}

BoxDecoration glassRowDecoration(BuildContext context, [double radius = 16]) {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;
  final accent = theme.colorScheme.primary;

  return BoxDecoration(
    color: isDark
        ? const Color(0xFF1A1B29).withValues(alpha: 0.62)
        : Colors.white.withValues(alpha: 0.90),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: isDark
          ? [
              Colors.white.withValues(alpha: 0.08),
              Colors.white.withValues(alpha: 0.025),
            ]
          : [
              Colors.white.withValues(alpha: 0.97),
              const Color(0xFFF7F4FD).withValues(alpha: 0.90),
            ],
    ),
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(
      color: isDark
          ? Colors.white.withValues(alpha: 0.09)
          : accent.withValues(alpha: 0.14),
    ),
    boxShadow: isDark
        ? null
        : [
            BoxShadow(
              color: const Color(0xFF2B224A).withValues(alpha: 0.045),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;

    final inner = Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.95, -0.92),
                radius: 1.15,
                colors: isDark
                    ? [
                        accent.withValues(alpha: 0.18),
                        accent.withValues(alpha: 0.04),
                        Colors.transparent,
                      ]
                    : [
                        accent.withValues(alpha: 0.105),
                        accent.withValues(alpha: 0.025),
                        Colors.transparent,
                      ],
                stops: const [0.0, 0.45, 1.0],
              ),
            ),
          ),
        ),
        Padding(padding: padding, child: child),
      ],
    );

    final box = CustomPaint(
      foregroundPainter: _RingPainter(
        borderRadius,
        isDark
            ? [
                Colors.white.withValues(alpha: 0.22),
                accent.withValues(alpha: 0.18),
                Colors.white.withValues(alpha: 0.05),
              ]
            : [
                Colors.white,
                accent.withValues(alpha: 0.24),
                const Color(0xFFC4BBE0).withValues(alpha: 0.40),
              ],
      ),
      child: Container(
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF151526).withValues(alpha: 0.78)
              : Colors.white.withValues(alpha: 0.94),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? [
                    const Color(0xFF282046).withValues(alpha: 0.60),
                    const Color(0xFF131322).withValues(alpha: 0.88),
                    const Color(0xFF0E0F1B).withValues(alpha: 0.94),
                  ]
                : [
                    Colors.white.withValues(alpha: 0.98),
                    const Color(0xFFF8F6FD).withValues(alpha: 0.93),
                  ],
          ),
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: isDark
                  ? Colors.black.withValues(alpha: 0.24)
                  : accent.withValues(alpha: 0.07),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
            if (!isDark)
              BoxShadow(
                color: const Color(0xFF2B224A).withValues(alpha: 0.04),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
          ],
        ),
        child: inner,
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
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;

    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? const [
                      Color(0xFF17132E),
                      Color(0xFF090A12),
                      Color(0xFF10101D),
                    ]
                  : const [
                      Color(0xFFF1EDFA),
                      Color(0xFFF8F7FF),
                      Color(0xFFECEAF8),
                    ],
              stops: const [0.0, 0.52, 1.0],
            ),
          ),
        ),
        if (!isDark) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.80, -0.86),
                radius: 1.0,
                colors: [
                  accent.withValues(alpha: 0.14),
                  Colors.transparent,
                ],
              ),
            ),
            child: const SizedBox.expand(),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.88, -0.10),
                radius: 0.95,
                colors: [
                  const Color(0xFFC7D2FE).withValues(alpha: 0.28),
                  Colors.transparent,
                ],
              ),
            ),
            child: const SizedBox.expand(),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.70, 0.85),
                radius: 1.0,
                colors: [
                  const Color(0xFFDDD6FE).withValues(alpha: 0.30),
                  Colors.transparent,
                ],
              ),
            ),
            child: const SizedBox.expand(),
          ),
        ] else ...[
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0.72, -0.92),
                radius: 1.05,
                colors: [
                  accent.withValues(alpha: 0.25),
                  accent.withValues(alpha: 0),
                ],
              ),
            ),
            child: const SizedBox.expand(),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.9, 0.72),
                radius: 0.95,
                colors: [
                  accent.withValues(alpha: 0.075),
                  accent.withValues(alpha: 0),
                ],
              ),
            ),
            child: const SizedBox.expand(),
          ),
        ],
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

class GlowFab extends StatelessWidget {
  final VoidCallback onPressed;
  final Widget child;

  const GlowFab({super.key, required this.onPressed, required this.child});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    final tint = Color.lerp(accent, Colors.white, isDark ? 0.30 : 0.20)!;

    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tint, accent, Color.lerp(accent, Colors.black, 0.12)!],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: isDark ? 0.32 : 0.68),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: isDark ? 0.42 : 0.24),
            blurRadius: 25,
            spreadRadius: -3,
            offset: const Offset(0, 9),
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
  bool shouldRepaint(covariant _RingPainter old) =>
      old.radius != radius || !listEquals(old.colors, colors);
}

class GlassCircle extends StatelessWidget {
  final double size;
  final Color glow;
  final Widget child;
  final bool darkBacking;

  const GlassCircle({
    super.key,
    required this.size,
    required this.glow,
    required this.child,
    this.darkBacking = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final useDarkSurface = darkBacking || isDark;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: useDarkSurface
                ? (darkBacking ? const Color(0xFF141126) : glow)
                    .withValues(alpha: isDark ? 0.28 : 0.22)
                : glow.withValues(alpha: 0.16),
            blurRadius: size * 0.44,
            spreadRadius: -size * 0.1,
          ),
        ],
      ),
      child: CustomPaint(
        foregroundPainter: _RingPainter(BorderRadius.circular(size / 2), [
          useDarkSurface
              ? Colors.white.withValues(alpha: 0.32)
              : Colors.white.withValues(alpha: 0.95),
          glow.withValues(alpha: useDarkSurface ? 0.18 : 0.20),
          useDarkSurface
              ? Colors.white.withValues(alpha: 0.08)
              : const Color(0xFF77708F).withValues(alpha: 0.18),
        ]),
        child: ClipOval(
          child: Stack(
            alignment: Alignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.35, -0.5),
                    radius: 1.15,
                    colors: useDarkSurface
                        ? [const Color(0xFF242038), const Color(0xFF0C0C16)]
                        : [const Color(0xFFFFFFFF), const Color(0xFFEBE7F5)],
                  ),
                ),
                child: const SizedBox.expand(),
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
                        Colors.white.withValues(
                          alpha: useDarkSurface ? 0.13 : 0.72,
                        ),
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

class LiquidCard extends StatefulWidget {
  final double level;
  final Color color;
  final double height;
  final Widget child;

  const LiquidCard({
    super.key,
    required this.level,
    required this.color,
    required this.child,
    this.height = 250,
  });

  @override
  State<LiquidCard> createState() => _LiquidCardState();
}

class _LiquidCardState extends State<LiquidCard>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  )..repeat();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (!_wave.isAnimating) _wave.repeat();
    } else {
      _wave.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(28);

    final lightStart = Color.lerp(widget.color, const Color(0xFF312E81), 0.30)!;
    final lightEnd = Color.lerp(widget.color, const Color(0xFF181136), 0.56)!;

    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: widget.color.withValues(alpha: 0.28),
                  blurRadius: 28,
                  offset: const Offset(0, 14),
                ),
              ],
      ),
      child: CustomPaint(
        foregroundPainter: _RingPainter(radius, [
          Colors.white.withValues(alpha: isDark ? 0.34 : 0.55),
          Colors.white.withValues(alpha: isDark ? 0.05 : 0.14),
          widget.color.withValues(alpha: 0.55),
        ]),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isDark
                        ? const [Color(0xFF1B1836), Color(0xFF0D0C18)]
                        : [lightStart, lightEnd],
                  ),
                ),
              ),
              RepaintBoundary(
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(begin: 0.0, end: widget.level),
                  duration: const Duration(milliseconds: 1200),
                  curve: Curves.easeOutCubic,
                  builder: (context, level, _) => CustomPaint(
                    painter: _LiquidPainter(_wave, level, widget.color),
                  ),
                ),
              ),
              IgnorePointer(child: CustomPaint(painter: _GlassPainter(radius))),
              widget.child,
            ],
          ),
        ),
      ),
    );
  }
}

class _LiquidPainter extends CustomPainter {
  final Animation<double> anim;
  final double level;
  final Color color;

  _LiquidPainter(this.anim, this.level, this.color) : super(repaint: anim);

  Path _wave(Size size, double base, double amp, double freq, double phase) {
    final p = Path()..moveTo(0, size.height);
    for (double x = 0; x <= size.width; x += 4) {
      final y =
          base + amp * math.sin((x / size.width) * freq * 2 * math.pi + phase);
      p.lineTo(x, y);
    }
    p.lineTo(size.width, size.height);
    p.close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final t = anim.value * 2 * math.pi;
    final fill = level.clamp(0.0, 1.0);
    final base = h - (h * 0.06 + h * 0.6 * fill);
    const amp1 = 9.0;
    const amp2 = 6.0;
    final hsl = HSLColor.fromColor(color);
    final light = hsl.withLightness(0.80).withSaturation(0.95).toColor();
    final deep = hsl.withLightness(0.22).withSaturation(0.75).toColor();
    final all = Offset.zero & size;

    canvas.drawRect(
      all,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, 1.3),
          radius: 1.2,
          colors: [color.withValues(alpha: 0.35), color.withValues(alpha: 0)],
        ).createShader(all),
    );

    final rectBack = Rect.fromLTWH(0, base - 30, w, h - base + 30);
    canvas.drawPath(
      _wave(size, base, amp2, 1.6, -t * 2 + 1.2),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            light.withValues(alpha: 0.42),
            color.withValues(alpha: 0.42),
          ],
        ).createShader(rectBack),
    );

    final front = _wave(size, base, amp1, 1.1, t);
    final rect = Rect.fromLTWH(0, base - 20, w, h - base + 20);
    canvas.drawPath(
      front,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [light.withValues(alpha: 0.96), color, deep],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(rect),
    );

    canvas.save();
    canvas.clipPath(front);
    final glow = Rect.fromLTWH(0, base - 10, w, 70);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.28),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(glow),
    );
    final sx = -w * 0.4 + w * 2.0 * anim.value;
    final sheen = Rect.fromLTWH(sx - w * 0.2, base - 30, w * 0.4, h);
    canvas.drawRect(
      sheen,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: 0.20),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(sheen),
    );
    canvas.restore();

    final crest = Path();
    for (double x = 0; x <= w; x += 4) {
      final y = base + amp1 * math.sin((x / w) * 1.1 * 2 * math.pi + t);
      if (x == 0) {
        crest.moveTo(x, y);
      } else {
        crest.lineTo(x, y);
      }
    }
    canvas.drawPath(
      crest,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..color = light.withValues(alpha: 0.55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawPath(
      crest,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = Colors.white.withValues(alpha: 0.85),
    );
    canvas.drawPath(
      crest.shift(const Offset(0, 4)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = light.withValues(alpha: 0.45),
    );

    final top = base + amp1 + 6;
    for (var i = 0; i < 6; i++) {
      final prog = (anim.value * (1 + i % 3) + i * 0.17) % 1.0;
      final bx = w * (0.12 + i * 0.15) + 6 * math.sin(t * 2 + i);
      final by = h - prog * (h - top);
      if (by < top) continue;
      final r = 3.0 + (i % 3) * 2.0;
      canvas.drawCircle(
        Offset(bx, by),
        r,
        Paint()..color = Colors.white.withValues(alpha: 0.12),
      );
      canvas.drawCircle(
        Offset(bx, by),
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9
          ..color = Colors.white.withValues(alpha: 0.45),
      );
      canvas.drawCircle(
        Offset(bx - r * 0.4, by - r * 0.4),
        r * 0.28,
        Paint()..color = Colors.white.withValues(alpha: 0.8),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidPainter old) =>
      old.level != level || old.color != color;
}

class _GlassPainter extends CustomPainter {
  final BorderRadius radius;

  const _GlassPainter(this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = radius.toRRect(rect);
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 18
        ..color = Colors.black.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.18),
            Colors.white.withValues(alpha: 0),
          ],
          stops: const [0.0, 0.45],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlassPainter old) => false;
}

/// Style #6 (Floating Center Button) + Style #2 (Neon Lens Active Glow) dock.
/// Tab indices stay frozen: 0=Home, 1=Transactions, 2=Bills, 3=Reports, 4=Settings.
class GlassNavBar extends StatelessWidget {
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

  int? get _activeSlot {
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

  Widget _dockItem(BuildContext context, int tabIdx) {
    final active = tabIdx == index;
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    final foreground = theme.colorScheme.onSurface;

    return Semantics(
      button: true,
      selected: active,
      label: _labels[tabIdx],
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (!active) HapticFeedback.selectionClick();
          onChanged(tabIdx);
        },
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: active ? 1.0 : 0.0),
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => Icon(
              active ? _activeIcons[tabIdx] : _icons[tabIdx],
              size: 23 + 3 * t,
              color: Color.lerp(
                foreground.withValues(alpha: 0.56),
                isDark ? Colors.white : accent,
                t,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _neonLens(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final foreground = theme.colorScheme.onSurface;
    final activeSlot = _activeSlot;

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
                                      if (activeSlot != null)
                                        AnimatedPositioned(
                                          duration:
                                              const Duration(milliseconds: 320),
                                          curve: Curves.easeOutCubic,
                                          left: activeSlot * slot + 5,
                                          top: 7,
                                          width: slot - 10,
                                          height: dockHeight - 14,
                                          child: _neonLens(context),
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
                                onAddPressed();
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