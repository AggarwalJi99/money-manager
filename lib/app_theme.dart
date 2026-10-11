import 'dart:math' as math;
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
    with SingleTickerProviderStateMixin {
  late final AnimationController _wave = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 8),
  )..repeat();

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(28);
    return SizedBox(
      height: widget.height,
      child: CustomPaint(
        foregroundPainter: _RingPainter(radius, [
          Colors.white.withValues(alpha: 0.34),
          Colors.white.withValues(alpha: 0.05),
          widget.color.withValues(alpha: 0.45),
        ]),
        child: ClipRRect(
          borderRadius: radius,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1B1836), Color(0xFF0D0C18)],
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
              IgnorePointer(
                child: CustomPaint(painter: _GlassPainter(radius)),
              ),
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
      final y = base +
          amp * math.sin((x / size.width) * freq * 2 * math.pi + phase);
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
          colors: [light.withValues(alpha: 0.42), color.withValues(alpha: 0.42)],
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
        ..color = Colors.black.withValues(alpha: 0.45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.16),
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
