import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart'
    show FilteringTextInputFormatter, HapticFeedback;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_theme.dart' show FTColors;

/// Glassy OTP Verification Dialog ("Glassy OTP V15" style).
///
/// A frosted, animated, reusable OTP dialog that matches FinTrack's dark
/// navy/purple glass theme and `finTrackAccentColor`, with clean Light mode
/// support. Configurable length (`codeLength`, default 6). Wires up for
/// Email OTP sign-in / sign-up and Forgot Password recovery.
///
/// Usage:
///   showDialog<void>(
///     context: context,
///     builder: (_) => GlassyOtpDialog(
///       email: 'a•••@gmail.com',
///       codeLength: 6,
///       onVerified: (code) => _verifyCode(email, code),
///       onResend: () => _resendCode(email),
///     ),
///   );
class GlassyOtpDialog extends StatefulWidget {
  final String email;
  final int codeLength;
  final ValueChanged<String> onVerified;
  final VoidCallback? onResend;
  /// Optional async verification callback. Return true when the code is valid.
  final Future<bool> Function(String code)? onVerify;
  final Color? accentColor;
  final Color? surfaceColor;

  const GlassyOtpDialog({
    super.key,
    required this.email,
    this.codeLength = 6,
    required this.onVerified,
    this.onResend,
    this.onVerify,
    this.accentColor,
    this.surfaceColor,
  });

  static Future<void> show(BuildContext context, {
    required String email,
    int codeLength = 6,
    required ValueChanged<String> onVerified,
    VoidCallback? onResend,
    Future<bool> Function(String code)? onVerify,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => GlassyOtpDialog(
        email: email,
        codeLength: codeLength,
        onVerified: onVerified,
        onResend: onResend,
        onVerify: onVerify,
      ),
    ).then((_) {});
  }

  @override
  State<GlassyOtpDialog> createState() => _GlassyOtpDialogState();
}

class _GlassyOtpDialogState extends State<GlassyOtpDialog>
    with SingleTickerProviderStateMixin {
  // ---------- Animation controllers ----------
  late final AnimationController _shake;
  late final AnimationController _slide;      // boxes -> grid (verifying)
  late final AnimationController _fade;       // cross-fade between states
  late final AnimationController _badge;      // boxes -> badge morph
  late final AnimationController _check;      // checkmark draw
  late final AnimationController _lines;      // connecting lines draw

  // ---------- Dialog lifecycle state ----------
  // initial | verifying | verified | badge | final
  String _phase = 'initial';
  String? _error;
  bool _verifying = false;
  bool _resendEnabled = false;
  int _resendSeconds = 30;
  Timer? _resendTimer;

  // ---------- OTP input ----------
  final List<String> _digits = [];
  final FocusNode _focusNode = FocusNode();
  final TextEditingController _textController = TextEditingController();
  late final int _gridRows;
  late final int _gridCols;

  Color _surface(BuildContext context) {
    if (widget.surfaceColor != null) return widget.surfaceColor!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? const Color(0xFF151625) : Colors.white;
  }

  Color _accent(BuildContext context) =>
      widget.accentColor ?? Theme.of(context).colorScheme.primary;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  String get _maskedEmail {
    final parts = widget.email.split('@');
    if (parts.length != 2) return widget.email;
    final local = parts[0];
    final masked = local.length <= 2
        ? local.replaceAll(RegExp(r'.'), '•')
        : '${local.substring(0, 2)}••••';
    return '$masked@${parts[1]}';
  }

  @override
  void initState() {
    super.initState();
    _digits.addAll(List.filled(widget.codeLength, ''));

    _gridRows = widget.codeLength == 4 ? 2 : 3;
    _gridCols = widget.codeLength == 4 ? 2 : 2;

    _shake = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 400),
    );
    _slide = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 550),
    );
    _fade = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 450),
    );
    _badge = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 500),
    );
    _check = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 550),
    );
    _lines = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 700),
    );

    _startResendCountdown();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  void _startResendCountdown() {
    _resendSeconds = 30;
    _resendEnabled = false;
    _resendTimer?.cancel();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _resendSeconds--;
        if (_resendSeconds <= 0) {
          _resendEnabled = true;
          _resendTimer?.cancel();
        }
      });
    });
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _shake.dispose();
    _slide.dispose();
    _fade.dispose();
    _badge.dispose();
    _check.dispose();
    _lines.dispose();
    _focusNode.dispose();
    _textController.dispose();
    super.dispose();
  }

  // ---------- OTP input handling ----------

  void _onCodeChanged(String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '').split('');
    final trimmed = digits.take(widget.codeLength).join();
    setState(() {
      for (var i = 0; i < widget.codeLength; i++) {
        _digits[i] = i < trimmed.length ? trimmed[i] : '';
      }
      _error = null;
    });
    _textController.value = _textController.value.copyWith(
      text: trimmed,
      selection: TextSelection.collapsed(offset: trimmed.length),
    );
    if (trimmed.length == widget.codeLength) {
      _submitVerify();
    }
  }

  Future<void> _submitVerify() async {
    if (_verifying) return;
    final code = _digits.join();
    if (code.length != widget.codeLength) return;

    setState(() {
      _verifying = true;
      _error = null;
      _phase = 'verifying';
      _slide.forward();
    });
    HapticFeedback.lightImpact();

    bool ok;
    if (widget.onVerify != null) {
      ok = await widget.onVerify!(code);
    } else {
      ok = await _verifySupabaseOtp(code);
    }

    if (!mounted) return;
    if (ok) {
      _markVerified();
    } else {
      setState(() {
        _verifying = false;
        _phase = 'initial';
        _error = 'Incorrect code. Please try again.';
        _slide.reverse();
      });
      _shake.forward();
      HapticFeedback.heavyImpact();
      setState(() {
        for (var i = 0; i < widget.codeLength; i++) {
          _digits[i] = '';
        }
      });
      _textController.clear();
      _focusNode.requestFocus();
    }
  }

  Future<bool> _verifySupabaseOtp(String code) async {
    try {
      await Supabase.instance.client.auth.verifyOTP(
        type: OtpType.email,
        email: widget.email,
        token: code,
      );
      return true;
    } on AuthException catch (_) {
      return false;
    } catch (_) {
      return false;
    }
  }

  void _markVerified() {
    setState(() {
      _verifying = false;
      _phase = 'verified';
    });
    _lines.forward();
    _check.forward();
    widget.onVerified(_digits.join());

    Future.delayed(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      setState(() => _phase = 'badge');
      _badge.forward();
    });
    Future.delayed(const Duration(milliseconds: 1900), () {
      if (!mounted) return;
      setState(() => _phase = 'final');
      _fade.forward();
    });
  }

  // ---------- UI building blocks ----------

  BoxDecoration _digitBoxDecoration({bool active = false, bool error = false}) {
    final accent = _accent(context);
    final surface = _surface(context);
    return BoxDecoration(
      color: active
          ? accent.withValues(alpha: _isDark ? 0.18 : 0.10)
          : surface.withValues(alpha: _isDark ? 0.5 : 0.85),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: error
            ? FTColors.expense
            : (active
                ? accent
                : Colors.white.withValues(alpha: _isDark ? 0.22 : 0.45)),
        width: active ? 2.0 : 1.2,
      ),
      boxShadow: error || active
          ? [
              BoxShadow(
                color: (error ? FTColors.expense : accent)
                    .withValues(alpha: _isDark ? 0.35 : 0.25),
                blurRadius: active ? 16 : 8,
                spreadRadius: active ? 1 : 0,
              ),
            ]
          : null,
    );
  }

  Widget _digitBoxes(BuildContext context, double width) {
    final isGrid = _phase == 'verifying' ||
        _phase == 'verified' ||
        _phase == 'badge' ||
        _phase == 'final';
    const gap = 10.0;
    final containerHeight = _gridRows > 1 ? 156.0 : 60.0;
    final singleBoxSize = math.min(
      (width - gap * (widget.codeLength - 1)) / widget.codeLength,
      52.0,
    );
    final singleTotalWidth =
        widget.codeLength * singleBoxSize + (widget.codeLength - 1) * gap;
    final singleOffsetX = math.max(0.0, (width - singleTotalWidth) / 2);
    final singleOffsetY = math.max(0.0, (containerHeight - singleBoxSize) / 2);

    final gridBoxW = math.min(
      (width - gap * (_gridCols - 1)) / _gridCols,
      78.0,
    );
    const gridBoxH = 44.0;
    final gridTotalWidth = _gridCols * gridBoxW + (_gridCols - 1) * gap;
    final gridTotalHeight = _gridRows * gridBoxH + (_gridRows - 1) * gap;
    final gridOffsetX = math.max(0.0, (width - gridTotalWidth) / 2);
    final gridOffsetY = math.max(0.0, (containerHeight - gridTotalHeight) / 2);

    return AnimatedBuilder(
      animation: _slide,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_slide.value);
        return Stack(
          children: List.generate(widget.codeLength, (i) {
            final col = i % _gridCols;
            final row = i ~/ _gridCols;
            final startX = singleOffsetX + i * (singleBoxSize + gap);
            final startY = singleOffsetY;
            final targetX = isGrid
                ? gridOffsetX + col * (gridBoxW + gap)
                : startX;
            final targetY = isGrid
                ? gridOffsetY + row * (gridBoxH + gap)
                : startY;
            final x = startX + (targetX - startX) * t;
            final y = startY + (targetY - startY) * t;
            final boxW = isGrid
                ? singleBoxSize + (gridBoxW - singleBoxSize) * t
                : singleBoxSize;
            final boxH = isGrid
                ? singleBoxSize + (gridBoxH - singleBoxSize) * t
                : singleBoxSize;
            final showingError = _phase == 'initial' && _error != null;
            return Positioned(
              left: x,
              top: y,
              child: SizedBox(
                width: boxW,
                height: boxH,
                child: GestureDetector(
                  onTap: () => _focusNode.requestFocus(),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    decoration: _digitBoxDecoration(
                      active: _digits[i].isNotEmpty,
                      error: showingError && i == 0,
                    ),
                    child: Center(
                      child: Text(
                        _digits[i],
                        style: TextStyle(
                          color: showingError && i == 0
                              ? FTColors.expense
                              : (_isDark ? Colors.white : const Color(0xFF1D1A30)),
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }

  Widget _build(BuildContext context) {
    final accent = _accent(context);
    final surface = _surface(context);
    final isDark = _isDark;
    final screenW = MediaQuery.of(context).size.width;
    final dialogW = math.min(screenW * 0.88, 420.0);

    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetAnimationDuration: Duration.zero,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            width: dialogW,
            constraints: const BoxConstraints(maxWidth: 420, maxHeight: 720),
            decoration: BoxDecoration(
              color: surface.withValues(alpha: isDark ? 0.82 : 0.92),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(
                color: Colors.white.withValues(alpha: isDark ? 0.14 : 0.30),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
                  blurRadius: 32,
                  offset: const Offset(0, 16),
                ),
                BoxShadow(
                  color: accent.withValues(alpha: isDark ? 0.25 : 0.14),
                  blurRadius: 40,
                  spreadRadius: -4,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: Stack(
                children: [
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 60,
                    child: IgnorePointer(
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              (_phase == 'verified' ||
                                      _phase == 'badge' ||
                                      _phase == 'final')
                                  ? FTColors.income.withValues(alpha: 0.55)
                                  : accent.withValues(
                                      alpha: isDark ? 0.35 : 0.25,
                                    ),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Hidden numeric TextField so keyboard input works reliably.
                  Positioned(
                    left: 0,
                    top: 0,
                    width: 1,
                    height: 1,
                    child: Opacity(
                      opacity: 0.0,
                      child: TextField(
                        focusNode: _focusNode,
                        controller: _textController,
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        maxLength: widget.codeLength,
                        showCursor: false,
                        enableInteractiveSelection: false,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          counterText: '',
                        ),
                        onChanged: _onCodeChanged,
                      ),
                    ),
                  ),
                  SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 22, 24, 18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _GlassBadge(
                          size: 62,
                          glow: (_phase == 'verified' ||
                                  _phase == 'badge' ||
                                  _phase == 'final')
                              ? FTColors.income
                              : accent,
                          icon: _phase == 'final'
                              ? const Icon(Icons.check_circle,
                                  color: Colors.white, size: 30)
                              : const Icon(Icons.mark_email_read_rounded,
                                  color: Colors.white, size: 30),
                        ),
                        const SizedBox(height: 18),

                        AnimatedCrossFade(
                          firstChild: _initialHeader(context),
                          secondChild: _finalHeader(context),
                          crossFadeState: _phase == 'final'
                              ? CrossFadeState.showSecond
                              : CrossFadeState.showFirst,
                          duration: const Duration(milliseconds: 450),
                        ),
                        const SizedBox(height: 20),

                        SizedBox(
                          width: double.infinity,
                          height: _gridRows > 1 ? 156 : 60,
                          child: LayoutBuilder(
                            builder: (context, constraints) =>
                                _digitBoxes(context, constraints.maxWidth),
                          ),
                        ),

                        if (_error != null && _phase == 'initial') ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: FTColors.expense.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: FTColors.expense.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.error_outline_rounded,
                                    color: FTColors.expense, size: 16),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _error!,
                                    style: const TextStyle(
                                      color: FTColors.expense,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 22),

                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: _buildVerifyButton(context),
                        ),
                        const SizedBox(height: 20),

                        _buildResendRow(context),
                      ],
                    ),
                  ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _initialHeader(BuildContext context) {
    final isDark = _isDark;
    return Column(
      children: [
        Text(
          'Check your inbox',
          style: TextStyle(
            color: isDark ? Colors.white : const Color(0xFF1D1A30),
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Enter the ${widget.codeLength}-digit code we sent to $_maskedEmail',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: isDark
                ? const Color(0xFFA5A5BC).withValues(alpha: 0.85)
                : const Color(0xFF5F5D78).withValues(alpha: 0.85),
            fontSize: 13.5,
          ),
        ),
      ],
    );
  }

  Widget _finalHeader(BuildContext context) {
    final isDark = _isDark;
    return Column(
      children: [
        const Icon(Icons.check_circle, color: FTColors.income, size: 36),
        const SizedBox(height: 10),
        Text(
          "You're verified",
          style: TextStyle(
            color: isDark ? Colors.white : const Color(0xFF1D1A30),
            fontSize: 20,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Your email is confirmed and your device is trusted.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: isDark
                ? const Color(0xFFA5A5BC).withValues(alpha: 0.85)
                : const Color(0xFF5F5D78).withValues(alpha: 0.85),
            fontSize: 13.5,
          ),
        ),
      ],
    );
  }

  Widget _buildVerifyButton(BuildContext context) {
    final accent = _accent(context);
    final isDark = _isDark;
    final showingSpinner = _phase == 'verifying' && _verifying;
    final verified = _phase == 'verified' ||
        _phase == 'badge' ||
        _phase == 'final';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: verified
            ? LinearGradient(
                colors: [
                  FTColors.income.withValues(alpha: 0.95),
                  FTColors.income,
                ],
              )
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [accent, Color.lerp(accent, Colors.black, 0.12)!],
              ),
        boxShadow: [
          BoxShadow(
            color: (verified ? FTColors.income : accent)
                .withValues(alpha: isDark ? 0.45 : 0.30),
            blurRadius: verified ? 22 : 16,
            spreadRadius: verified ? 1 : 0,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _phase == 'final'
              ? () => Navigator.pop(context, true)
              : (_verifying ? null : _submitVerify),
          child: Center(
            child: showingSpinner
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation(Colors.white),
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (verified && _phase != 'final')
                        const Icon(Icons.check, color: Colors.white, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        _phase == 'final'
                            ? 'Continue →'
                            : (_verifying ? 'Verifying…' : 'Verify code'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildResendRow(BuildContext context) {
    final isDark = _isDark;
    final accent = _accent(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'Didn\'t get a code? ',
          style: TextStyle(
            color: isDark ? const Color(0xFFA5A5BC) : const Color(0xFF5F5D78),
            fontSize: 12.5,
          ),
        ),
        GestureDetector(
          onTap: _resendEnabled
              ? () {
                  widget.onResend?.call();
                  _startResendCountdown();
                }
              : null,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            style: TextStyle(
              color: _resendEnabled ? accent : Colors.grey,
              fontSize: 12.5,
              fontWeight: _resendEnabled
                  ? FontWeight.w700
                  : FontWeight.w500,
            ),
            child: Text(
              _resendEnabled
                  ? 'Resend code'
                  : 'Resend in 0:${_resendSeconds.toString().padLeft(2, '0')}',
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _shake,
      builder: (context, child) {
        final shakeOffset = math.sin(_shake.value * math.pi * 8) * 6 * (1 - _shake.value);
        return Transform.translate(
          offset: Offset(shakeOffset, 0),
          child: _build(context),
        );
      },
    );
  }
}

/// Round glass badge used at top of the dialog.
class _GlassBadge extends StatelessWidget {
  final double size;
  final Color glow;
  final Widget icon;

  const _GlassBadge({
    required this.size,
    required this.glow,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.3, -0.4),
          radius: 1.1,
          colors: [
            glow.withValues(alpha: 0.35),
            Colors.transparent,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: glow.withValues(alpha: 0.4),
            blurRadius: size * 0.45,
            spreadRadius: -size * 0.08,
          ),
        ],
      ),
      child: ClipOval(
        child: Stack(
          alignment: Alignment.center,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(-0.35, -0.5),
                  radius: 1.15,
                  colors: [const Color(0xFF242038), const Color(0xFF0C0C16)],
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
                      Colors.white.withValues(alpha: 0.13),
                      Colors.white.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            icon,
          ],
        ),
      ),
    );
  }
}
