import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_theme.dart';

/// Full-screen Glassy OTP Verification Screen combining the original
/// GlassyOtpDialog choreography with the stable full-screen keyboard flow.
///
/// Animation sequence (ported from glassy_otp_dialog.dart):
/// 1. Initial row (1x6): glass boxes with focus glow, blinking caret, and
///    spring pop-in digits. Full-width transparent TextField + Paste button
///    keep the numeric keyboard, paste, and autofill working across Gmail
///    app switches.
/// 2. Verifying: keyboard drops smoothly and the 6 boxes slide & morph into
///    a 2x3 grid while the button shows a spinner.
/// 3. Wrong code: boxes slide back into a single row, clear out, and shake
///    horizontally with a red error banner, then refocus the keyboard.
/// 4. Verified: emerald connecting lines draw sequentially across all 6 grid
///    boxes (`_OtpLinesPainter`).
/// 5. Badge morph: lines fade out and all 6 boxes collapse into the center
///    while an 82x82 emerald gradient badge pops in (`easeOutBack`).
/// 6. Check draw: bold 5.5px white checkmark draws inside the emerald badge
///    (`_AnimatedCheckPainter`).
/// 7. Finale: expanding emerald outer ring fades in, header crossfades to
///    "You're verified", top badge switches to a checkmark, and the button
///    turns into "Continue →".
class GlassyOtpScreen extends StatefulWidget {
  final String email;
  final int codeLength;
  final ValueChanged<String> onVerified;
  final Future<bool> Function()? onResend;
  final Future<bool> Function(String code)? onVerify;
  final Color? accentColor;
  final Color? surfaceColor;

  const GlassyOtpScreen({
    super.key,
    required this.email,
    this.codeLength = 6,
    required this.onVerified,
    this.onResend,
    this.onVerify,
    this.accentColor,
    this.surfaceColor,
  });

  static Future<bool?> show(
    BuildContext context, {
    required String email,
    int codeLength = 6,
    required ValueChanged<String> onVerified,
    Future<bool> Function(String code)? onVerify,
    Future<bool> Function()? onResend,
  }) {
    return Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => GlassyOtpScreen(
          email: email,
          codeLength: codeLength,
          onVerified: onVerified,
          onResend: onResend,
          onVerify: onVerify,
        ),
      ),
    );
  }

  @override
  State<GlassyOtpScreen> createState() => _GlassyOtpScreenState();
}

class _GlassyOtpScreenState extends State<GlassyOtpScreen>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _pulse;
  late final AnimationController _shake;
  late final AnimationController _slide;
  late final AnimationController _lines;
  late final AnimationController _badge;
  late final AnimationController _check;
  late final AnimationController _fade;

  Timer? _resendTimer;
  DateTime? _resendEndsAt;
  final List<Timer> _phaseTimers = [];

  // initial | verifying | verified | badge | final
  String _phase = 'initial';
  String? _error;
  String? _info;
  bool _verifying = false;
  bool _resending = false;
  bool _didPop = false;
  bool _resendEnabled = false;
  int _resendSeconds = 30;

  final List<String> _digits = [];
  final FocusNode _focusNode = FocusNode();
  final TextEditingController _textController = TextEditingController();
  late final int _gridCols;
  late final int _gridRows;

  Color _surface(BuildContext context) {
    if (widget.surfaceColor != null) return widget.surfaceColor!;
    return _isDark ? const Color(0xFF151625) : Colors.white;
  }

  Color _accent(BuildContext context) =>
      widget.accentColor ?? Theme.of(context).colorScheme.primary;

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  bool get _isVerifiedPhase =>
      _phase == 'verified' || _phase == 'badge' || _phase == 'final';

  String get _code => _digits.join();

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
    WidgetsBinding.instance.addObserver(this);

    _digits.addAll(List.filled(widget.codeLength, ''));
    _gridCols = 2;
    _gridRows = (widget.codeLength / _gridCols).ceil();

    // AnimationBehavior.preserve keeps the entire sequence intact even if
    // Android reports disableAnimations (e.g. battery saver or 0x scale).
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
      animationBehavior: AnimationBehavior.preserve,
    )..repeat(reverse: true);

    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
      animationBehavior: AnimationBehavior.preserve,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed &&
            mounted &&
            _phase == 'initial') {
          _requestKeyboard();
        }
      });

    _slide = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
      animationBehavior: AnimationBehavior.preserve,
    );

    _lines = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
      animationBehavior: AnimationBehavior.preserve,
    );

    _badge = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
      animationBehavior: AnimationBehavior.preserve,
    );

    _check = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
      animationBehavior: AnimationBehavior.preserve,
    );

    _fade = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
      animationBehavior: AnimationBehavior.preserve,
    );

    _focusNode.addListener(_onFocusChanged);
    _startResendCountdown();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _requestKeyboard();
    });
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      if (!_pulse.isAnimating && !_isVerifiedPhase) {
        _pulse.repeat(reverse: true);
      }
      _syncCountdownFromClock();
      if (_phase == 'initial' && !_verifying) {
        Future<void>.delayed(const Duration(milliseconds: 160), () {
          if (mounted && _phase == 'initial' && !_verifying) {
            _requestKeyboard();
          }
        });
      }
    }
  }

  void _requestKeyboard() {
    if (!mounted) return;
    FocusScope.of(context).requestFocus(_focusNode);
    SystemChannels.textInput.invokeMethod<void>('TextInput.show');
  }

  void _hideKeyboard() {
    _focusNode.unfocus();
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  }

  void _startResendCountdown() {
    _resendEndsAt = DateTime.now().add(const Duration(seconds: 30));
    _resendEnabled = false;
    _resendSeconds = 30;
    _resendTimer?.cancel();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) {
        _resendTimer?.cancel();
        return;
      }
      _syncCountdownFromClock();
    });
  }

  void _syncCountdownFromClock() {
    final endsAt = _resendEndsAt;
    if (endsAt == null) return;
    final remaining = endsAt.difference(DateTime.now()).inSeconds;
    if (remaining <= 0) {
      _resendTimer?.cancel();
      if (mounted) {
        setState(() {
          _resendSeconds = 0;
          _resendEnabled = true;
        });
      }
    } else if (mounted) {
      setState(() {
        _resendSeconds = remaining;
        _resendEnabled = false;
      });
    }
  }

  void _schedulePhase(Duration delay, VoidCallback action) {
    _phaseTimers.add(
      Timer(delay, () {
        if (!mounted) return;
        action();
      }),
    );
  }

  void _cancelPhaseTimers() {
    for (final timer in _phaseTimers) {
      timer.cancel();
    }
    _phaseTimers.clear();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focusNode.removeListener(_onFocusChanged);
    _resendTimer?.cancel();
    _cancelPhaseTimers();
    _pulse.dispose();
    _shake.dispose();
    _slide.dispose();
    _lines.dispose();
    _badge.dispose();
    _check.dispose();
    _fade.dispose();
    _focusNode.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _onCodeChanged(String raw) {
    if (_verifying || _isVerifiedPhase) return;
    final digitsOnly = raw.replaceAll(RegExp(r'\D'), '');
    final trimmed = digitsOnly.length > widget.codeLength
        ? digitsOnly.substring(0, widget.codeLength)
        : digitsOnly;
    final prevLen = _digits.where((d) => d.isNotEmpty).length;

    if (_textController.text != trimmed) {
      _textController.value = TextEditingValue(
        text: trimmed,
        selection: TextSelection.collapsed(offset: trimmed.length),
      );
    }

    if (trimmed.length > prevLen) {
      HapticFeedback.selectionClick();
    }

    setState(() {
      for (var i = 0; i < widget.codeLength; i++) {
        _digits[i] = i < trimmed.length ? trimmed[i] : '';
      }
      _error = null;
      _info = null;
    });

    if (trimmed.length == widget.codeLength) {
      _submitVerify();
    }
  }

  Future<void> _pasteFromClipboard() async {
    if (_verifying || _isVerifiedPhase) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final digits = (data?.text ?? '').replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) {
      if (!mounted) return;
      setState(() => _info = 'No code found in clipboard.');
      return;
    }
    _onCodeChanged(digits);
  }

  Future<void> _handleResend() async {
    if (!_resendEnabled || _resending || widget.onResend == null) return;
    setState(() {
      _resending = true;
      _error = null;
      _info = null;
    });
    final ok = await widget.onResend!();
    if (!mounted) return;
    setState(() => _resending = false);
    if (ok) {
      _textController.clear();
      setState(() {
        for (var i = 0; i < widget.codeLength; i++) {
          _digits[i] = '';
        }
        _phase = 'initial';
        _info = 'A new code has been sent.';
      });
      _startResendCountdown();
      _requestKeyboard();
    } else {
      setState(() => _error = 'Could not resend code. Please try again.');
    }
  }

  Future<void> _submitVerify() async {
    if (_verifying || _isVerifiedPhase) return;
    final code = _code;
    if (code.length != widget.codeLength) {
      setState(() => _error = 'Enter all ${widget.codeLength} digits.');
      _requestKeyboard();
      return;
    }

    _hideKeyboard();
    final slideTimer = Stopwatch()..start();
    setState(() {
      _verifying = true;
      _error = null;
      _info = null;
      _phase = 'verifying';
    });
    _slide.forward(from: 0);
    HapticFeedback.lightImpact();

    bool ok;
    if (widget.onVerify != null) {
      ok = await widget.onVerify!(code);
    } else {
      ok = await _verifySupabaseOtp(code);
    }

    if (!mounted) return;

    if (ok) {
      // Let the 1x6 → 2x3 grid slide finish cleanly before emerald lines draw,
      // even when Supabase responds rapidly on 5G/Wi-Fi.
      final remainingMs = 520 - slideTimer.elapsedMilliseconds;
      if (remainingMs > 0) {
        await Future<void>.delayed(Duration(milliseconds: remainingMs));
        if (!mounted) return;
      }
      _markVerified();
    } else {
      setState(() {
        _verifying = false;
        _phase = 'initial';
        _error = 'Incorrect or expired code. Please try again.';
        for (var i = 0; i < widget.codeLength; i++) {
          _digits[i] = '';
        }
      });
      _textController.clear();
      _slide.reverse();
      _shake.forward(from: 0);
      HapticFeedback.heavyImpact();
    }
  }

  Future<bool> _verifySupabaseOtp(String code) async {
    try {
      await Supabase.instance.client.auth.verifyOTP(
        type: OtpType.email,
        email: widget.email.trim(),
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
    if (_isVerifiedPhase) return;
    _cancelPhaseTimers();
    setState(() {
      _verifying = false;
      _phase = 'verified';
    });
    _pulse.stop();
    _slide.value = 1.0;
    _lines.forward(from: 0);
    HapticFeedback.mediumImpact();

    _schedulePhase(const Duration(milliseconds: 650), () {
      setState(() => _phase = 'badge');
      _badge.forward(from: 0);
    });
    _schedulePhase(const Duration(milliseconds: 900), () {
      _check.forward(from: 0);
    });
    _schedulePhase(const Duration(milliseconds: 1450), () {
      setState(() => _phase = 'final');
      _fade.forward(from: 0);
      HapticFeedback.lightImpact();
    });
  }

  void _finishVerified() {
    if (_didPop) return;
    _didPop = true;
    final code = _code;
    Navigator.of(context).pop(true);
    widget.onVerified(code);
  }

  BoxDecoration _digitBoxDecoration({
    bool active = false,
    bool hasValue = false,
    bool error = false,
    bool verified = false,
    double pulse = 0.0,
  }) {
    final accent = _accent(context);
    final surface = _surface(context);
    final isDark = _isDark;
    final borderColor = verified
        ? FTColors.income
        : error
            ? FTColors.expense
            : active
                ? Color.lerp(accent, Colors.white, isDark ? 0.25 * pulse : 0.0) ??
                    accent
                : hasValue
                    ? accent
                    : isDark
                        ? Colors.white.withValues(alpha: 0.22)
                        : accent.withValues(alpha: 0.26);

    return BoxDecoration(
      color: verified
          ? FTColors.income.withValues(alpha: isDark ? 0.18 : 0.12)
          : (active || hasValue)
              ? accent.withValues(
                  alpha: isDark
                      ? 0.16 + (active ? 0.08 * pulse : 0.02)
                      : 0.09 + (active ? 0.05 * pulse : 0.02),
                )
              : surface.withValues(alpha: isDark ? 0.60 : 0.90),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: borderColor,
        width: (active || hasValue || verified || error) ? 2.0 : 1.2,
      ),
      boxShadow: (error || active || hasValue || verified)
          ? [
              BoxShadow(
                color: (verified
                        ? FTColors.income
                        : error
                            ? FTColors.expense
                            : accent)
                    .withValues(
                  alpha: isDark
                      ? (verified ? 0.38 : (active ? 0.26 + 0.16 * pulse : 0.28))
                      : (verified ? 0.26 : 0.18),
                ),
                blurRadius: (active || hasValue || verified) ? 16 : 8,
                spreadRadius: (active || verified) ? 1 : 0,
              ),
            ]
          : null,
    );
  }

  Widget _digitBoxes(BuildContext context, double width) {
    const gap = 10.0;
    final containerHeight = _gridRows > 1 ? 162.0 : 64.0;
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
    const gridBoxH = 42.0;
    final gridTotalWidth = _gridCols * gridBoxW + (_gridCols - 1) * gap;
    final gridTotalHeight = _gridRows * gridBoxH + (_gridRows - 1) * gap;
    final gridOffsetX = math.max(0.0, (width - gridTotalWidth) / 2);
    final gridOffsetY = math.max(0.0, (containerHeight - gridTotalHeight) / 2);

    final center = Offset(width / 2, containerHeight / 2);
    final gridCenters = List<Offset>.generate(widget.codeLength, (i) {
      final col = i % _gridCols;
      final row = i ~/ _gridCols;
      final left = gridOffsetX + col * (gridBoxW + gap);
      final top = gridOffsetY + row * (gridBoxH + gap);
      return Offset(left + gridBoxW / 2, top + gridBoxH / 2);
    });

    final filledCount = _digits.where((d) => d.isNotEmpty).length;
    final inputLocked = _verifying || _isVerifiedPhase;
    final accent = _accent(context);

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([
          _pulse,
          _slide,
          _lines,
          _badge,
          _check,
          _fade,
        ]),
        builder: (context, _) {
          final pulse = _pulse.value;
          final slideT = Curves.easeOutCubic.transform(_slide.value);
          final lineT = Curves.easeOutCubic.transform(_lines.value);
          final badgeT = Curves.easeInOutCubic.transform(_badge.value);
          final badgePop = Curves.easeOutBack.transform(_badge.value);
          final checkT = Curves.easeOutCubic.transform(_check.value);
          final fadeT = Curves.easeOutCubic.transform(_fade.value);
          final showingError = _phase == 'initial' && _error != null;

          return SizedBox(
            width: width,
            height: containerHeight,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // 1) Emerald connecting lines across the 2x3 grid
                if (lineT > 0 && badgeT < 0.99)
                  Positioned.fill(
                    child: Opacity(
                      opacity: (1.0 - badgeT).clamp(0.0, 1.0),
                      child: CustomPaint(
                        painter: _OtpLinesPainter(
                          points: gridCenters,
                          progress: lineT,
                          color: FTColors.income,
                        ),
                      ),
                    ),
                  ),
                // 2) Morphing digit boxes (1x6 row -> 2x3 grid → collapse to center)
                if (badgeT < 0.99)
                  ...List.generate(widget.codeLength, (i) {
                    final col = i % _gridCols;
                    final row = i ~/ _gridCols;
                    final startX = singleOffsetX + i * (singleBoxSize + gap);
                    final startY = singleOffsetY;
                    final gridX = gridOffsetX + col * (gridBoxW + gap);
                    final gridY = gridOffsetY + row * (gridBoxH + gap);

                    final gx = startX + (gridX - startX) * slideT;
                    final gy = startY + (gridY - startY) * slideT;
                    final boxW =
                        singleBoxSize + (gridBoxW - singleBoxSize) * slideT;
                    final boxH =
                        singleBoxSize + (gridBoxH - singleBoxSize) * slideT;

                    final targetCenterX = center.dx - boxW / 2;
                    final targetCenterY = center.dy - boxH / 2;
                    final x = gx + (targetCenterX - gx) * badgeT;
                    final y = gy + (targetCenterY - gy) * badgeT;

                    final isActiveSlot = !inputLocked &&
                        _focusNode.hasFocus &&
                        i == filledCount &&
                        filledCount < widget.codeLength;
                    final char = _digits[i];

                    return Positioned(
                      left: x,
                      top: y,
                      child: Opacity(
                        opacity: (1.0 - badgeT).clamp(0.0, 1.0),
                        child: Transform.scale(
                          scale: 1.0 - 0.55 * badgeT,
                          child: Container(
                            width: boxW,
                            height: boxH,
                            decoration: _digitBoxDecoration(
                              active: isActiveSlot,
                              hasValue: char.isNotEmpty,
                              error: showingError,
                              verified: _isVerifiedPhase,
                              pulse: pulse,
                            ),
                            child: Center(
                              child: char.isNotEmpty
                                  ? Text(
                                      char,
                                      style: TextStyle(
                                        color: _isVerifiedPhase
                                            ? FTColors.income
                                            : showingError
                                                ? FTColors.expense
                                                : (_isDark
                                                    ? Colors.white
                                                    : const Color(0xFF1D1A30)),
                                        fontSize: boxH < 40 ? 19 : 22,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    )
                                  : (isActiveSlot
                                      ? Opacity(
                                          opacity: pulse > 0.35 ? 1.0 : 0.15,
                                          child: Container(
                                            width: 2.2,
                                            height: 22,
                                            decoration: BoxDecoration(
                                              color: accent,
                                              borderRadius:
                                                  BorderRadius.circular(2),
                                            ),
                                          ),
                                        )
                                      : null),
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                // 3) Full-width transparent TextField over the single row so
                //    keyboard, autofill, and long-press paste work reliably.
                if (!inputLocked)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: math.max(0.0, singleOffsetY - 8),
                    height: singleBoxSize + 16,
                    child: TextField(
                      controller: _textController,
                      focusNode: _focusNode,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      enableSuggestions: false,
                      autocorrect: false,
                      showCursor: false,
                      enableInteractiveSelection: true,
                      maxLength: widget.codeLength,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(widget.codeLength),
                      ],
                      style: const TextStyle(
                        color: Colors.transparent,
                        fontSize: 20,
                      ),
                      cursorColor: Colors.transparent,
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        counterText: '',
                        contentPadding: EdgeInsets.zero,
                      ),
                      onChanged: _onCodeChanged,
                      onTap: _requestKeyboard,
                      onSubmitted: (_) => _submitVerify(),
                    ),
                  ),
                // 4) Emerald badge pop + bold white checkmark draw + expanding halo ring
                if (badgeT > 0.01)
                  Center(
                    child: SizedBox(
                      width: 118,
                      height: 118,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          if (fadeT > 0)
                            Opacity(
                              opacity: (0.50 * fadeT).clamp(0.0, 1.0),
                              child: Transform.scale(
                                scale: 0.85 + 0.35 * fadeT,
                                child: Container(
                                  width: 108,
                                  height: 108,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: FTColors.income,
                                      width: 2.2,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          Transform.scale(
                            scale: badgePop.clamp(0.0, 1.12),
                            child: Container(
                              width: 82,
                              height: 82,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color.lerp(
                                      FTColors.income,
                                      Colors.white,
                                      0.20,
                                    )!,
                                    FTColors.income,
                                  ],
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: FTColors.income.withValues(
                                      alpha: 0.45,
                                    ),
                                    blurRadius: 28,
                                    spreadRadius: 2,
                                  ),
                                ],
                              ),
                              child: CustomPaint(
                                painter: _AnimatedCheckPainter(
                                  progress: checkT,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _initialHeader(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _verifying ? 'Verifying code…' : 'Check your inbox',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: onSurface,
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _verifying
              ? 'Confirming your 6-digit code…'
              : 'Enter the ${widget.codeLength}-digit code sent to $_maskedEmail',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: onSurface.withValues(alpha: 0.68),
            fontSize: 13.5,
          ),
        ),
      ],
    );
  }

  Widget _finalHeader(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          "You're verified",
          textAlign: TextAlign.center,
          style: TextStyle(
            color: onSurface,
            fontSize: 22,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Your email is confirmed and your account is ready.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: onSurface.withValues(alpha: 0.68),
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
    final verified = _isVerifiedPhase;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
      height: 52,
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
              ? _finishVerified
              : ((_verifying || verified) ? null : _submitVerify),
          child: Center(
            child: showingSpinner
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (verified && _phase != 'final') ...[
                        const Icon(
                          Icons.check_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        _phase == 'final'
                            ? 'Continue →'
                            : (verified ? 'Verified!' : 'Verify Code'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.3,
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
    final accent = _accent(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          "Didn't get a code? ",
          style: TextStyle(
            color: onSurface.withValues(alpha: 0.62),
            fontSize: 12.5,
          ),
        ),
        GestureDetector(
          onTap: _resendEnabled && !_resending ? _handleResend : null,
          child: AnimatedDefaultTextStyle(
            duration: const Duration(milliseconds: 200),
            style: TextStyle(
              color: _resendEnabled && !_resending
                  ? accent
                  : onSurface.withValues(alpha: 0.42),
              fontSize: 12.5,
              fontWeight:
                  _resendEnabled && !_resending ? FontWeight.w700 : FontWeight.w500,
            ),
            child: Text(
              _resending
                  ? 'Sending…'
                  : _resendEnabled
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
    final accent = _accent(context);
    final isDark = _isDark;
    final badgeColor = _isVerifiedPhase ? FTColors.income : accent;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || _didPop) return;
        if (_phase == 'final') {
          _finishVerified();
        } else {
          _didPop = true;
          Navigator.of(context).pop(false);
        }
      },
      child: AuroraScaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () {
              if (_didPop) return;
              if (_phase == 'final') {
                _finishVerified();
              } else {
                _didPop = true;
                Navigator.of(context).pop(false);
              }
            },
          ),
          title: const Text('Verify Email'),
        ),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: AnimatedBuilder(
                  animation: _shake,
                  builder: (context, child) {
                    final dx = math.sin(_shake.value * math.pi * 8) *
                        6 *
                        (1 - _shake.value);
                    return Transform.translate(
                      offset: Offset(dx, 0),
                      child: child,
                    );
                  },
                  child: GlassCard(
                    blur: false,
                    padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
                    borderRadius: BorderRadius.circular(26),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GlassCircle(
                          size: 64,
                          glow: badgeColor,
                          child: Icon(
                            _phase == 'final'
                                ? Icons.check_circle_rounded
                                : Icons.mark_email_read_rounded,
                            color: _isVerifiedPhase ? FTColors.income : accent,
                            size: 30,
                          ),
                        ),
                        const SizedBox(height: 18),
                        AnimatedCrossFade(
                          firstChild: _initialHeader(context),
                          secondChild: _finalHeader(context),
                          crossFadeState: _phase == 'final'
                              ? CrossFadeState.showSecond
                              : CrossFadeState.showFirst,
                          duration: const Duration(milliseconds: 420),
                          alignment: Alignment.topCenter,
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          height: _gridRows > 1 ? 162 : 64,
                          child: LayoutBuilder(
                            builder: (context, constraints) =>
                                _digitBoxes(context, constraints.maxWidth),
                          ),
                        ),
                        if (!_verifying && !_isVerifiedPhase) ...[
                          TextButton.icon(
                            onPressed: _pasteFromClipboard,
                            icon: Icon(
                              Icons.content_paste_rounded,
                              size: 16,
                              color: accent,
                            ),
                            label: Text(
                              'Paste code',
                              style: TextStyle(
                                color: accent,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ] else ...[
                          const SizedBox(height: 10),
                        ],
                        AnimatedSize(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          child: Column(
                            children: [
                              if (_error != null && _phase == 'initial') ...[
                                const SizedBox(height: 6),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color:
                                        FTColors.expense.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: FTColors.expense
                                          .withValues(alpha: 0.38),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.error_outline_rounded,
                                        color: FTColors.expense,
                                        size: 16,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _error!,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: isDark
                                                ? FTColors.expense
                                                : Color.lerp(
                                                    FTColors.expense,
                                                    Colors.black,
                                                    0.22,
                                                  ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                              if (_info != null && _error == null) ...[
                                const SizedBox(height: 6),
                                Text(
                                  _info!,
                                  style: const TextStyle(
                                    color: FTColors.income,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: _buildVerifyButton(context),
                        ),
                        if (widget.onResend != null && !_isVerifiedPhase) ...[
                          const SizedBox(height: 18),
                          _buildResendRow(context),
                        ],
                      ],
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

class _OtpLinesPainter extends CustomPainter {
  final List<Offset> points;
  final double progress;
  final Color color;

  const _OtpLinesPainter({
    required this.points,
    required this.progress,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2 || progress <= 0) return;

    final path = Path()..moveTo(points[0].dx, points[0].dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }

    final paint = Paint()
      ..color = color.withValues(alpha: 0.78)
      ..strokeWidth = 2.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final metric in path.computeMetrics()) {
      canvas.drawPath(
        metric.extractPath(0, metric.length * progress.clamp(0.0, 1.0)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _OtpLinesPainter old) =>
      old.progress != progress || old.color != color;
}

class _AnimatedCheckPainter extends CustomPainter {
  final double progress;

  const _AnimatedCheckPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;

    final path = Path()
      ..moveTo(size.width * 0.27, size.height * 0.52)
      ..lineTo(size.width * 0.43, size.height * 0.67)
      ..lineTo(size.width * 0.74, size.height * 0.35);

    final paint = Paint()
      ..color = Colors.white
      ..strokeWidth = 5.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final metric in path.computeMetrics()) {
      canvas.drawPath(
        metric.extractPath(0, metric.length * progress.clamp(0.0, 1.0)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _AnimatedCheckPainter old) =>
      old.progress != progress;
}
