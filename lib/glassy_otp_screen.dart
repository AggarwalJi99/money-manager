import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_theme.dart';

/// Full-screen Glassy OTP Verification Screen with full animations.
///
/// Features:
/// - Real transparent numeric TextField over digit boxes so keyboard, paste,
///   and autofill always work reliably (including after returning from Gmail).
/// - Breathing glow halo around the badge (AnimationBehavior.preserve).
/// - Entrance fade + slide animation on open.
/// - Focus-reactive active digit box glow + blinking vertical caret cursor.
/// - Spring pop-in animation on every typed/pasted digit.
/// - Sweeping rotating ring arc around the badge while verifying.
/// - Shake + red flash animation on invalid/expired codes.
/// - Animated emerald ring expansion + stroke-drawn checkmark on success.
/// - Wall-clock accurate resend cooldown timer across app switches.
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
  late final AnimationController _entrance;
  late final CurvedAnimation _enterFade;
  late final Animation<Offset> _enterSlide;
  late final AnimationController _pulse;
  late final AnimationController _spin;
  late final AnimationController _shake;
  late final AnimationController _check;

  Timer? _resendTimer;
  DateTime? _resendEndsAt;

  String _phase = 'initial'; // initial | error | verifying | verified
  String? _error;
  String? _info;
  bool _verifying = false;
  bool _resending = false;
  bool _didPop = false;
  bool _resendEnabled = false;
  int _resendSeconds = 30;

  final FocusNode _focusNode = FocusNode();
  final TextEditingController _textController = TextEditingController();
  String _code = '';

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
    WidgetsBinding.instance.addObserver(this);

    // AnimationBehavior.preserve keeps the OTP badge pulse, caret blink,
    // verify spinner, and success checkmark running at their real durations
    // even if Android reports disableAnimations (e.g. battery saver or 0x scale).
    _entrance = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
      animationBehavior: AnimationBehavior.preserve,
    )..forward();

    _enterFade = CurvedAnimation(
      parent: _entrance,
      curve: Curves.easeOutCubic,
    );
    _enterSlide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(_enterFade);

    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
      animationBehavior: AnimationBehavior.preserve,
    )..repeat(reverse: true);

    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
      animationBehavior: AnimationBehavior.preserve,
    );

    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
      animationBehavior: AnimationBehavior.preserve,
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed &&
            mounted &&
            _phase != 'verified') {
          _requestKeyboard();
        }
      });

    _check = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
      animationBehavior: AnimationBehavior.preserve,
    );

    // Rebuild immediately on focus changes so the active digit glow and
    // blinking caret always update (including after returning from Gmail).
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
      if (!_pulse.isAnimating && _phase != 'verified') {
        _pulse.repeat(reverse: true);
      }
      if (_verifying && !_spin.isAnimating) {
        _spin.repeat();
      }
      _syncCountdownFromClock();
      if (_phase != 'verified' && !_verifying) {
        Future<void>.delayed(const Duration(milliseconds: 160), () {
          if (mounted && _phase != 'verified') _requestKeyboard();
        });
      }
    }
  }

  void _requestKeyboard() {
    if (!mounted) return;
    FocusScope.of(context).requestFocus(_focusNode);
    SystemChannels.textInput.invokeMethod<void>('TextInput.show');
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

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focusNode.removeListener(_onFocusChanged);
    _resendTimer?.cancel();
    _enterFade.dispose();
    _entrance.dispose();
    _pulse.dispose();
    _spin.dispose();
    _shake.dispose();
    _check.dispose();
    _focusNode.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _onCodeChanged(String raw) {
    if (_verifying || _phase == 'verified') return;
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    final trimmed = digits.length > widget.codeLength
        ? digits.substring(0, widget.codeLength)
        : digits;

    if (_textController.text != trimmed) {
      _textController.value = TextEditingValue(
        text: trimmed,
        selection: TextSelection.collapsed(offset: trimmed.length),
      );
    }

    if (trimmed.length > _code.length) {
      HapticFeedback.selectionClick();
    }

    setState(() {
      _code = trimmed;
      _error = null;
      _info = null;
      if (_phase == 'error') _phase = 'initial';
    });

    if (trimmed.length == widget.codeLength) {
      _submitVerify();
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    final digits = text.replaceAll(RegExp(r'\D'), '');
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
        _code = '';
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
    if (_verifying || _phase == 'verified') return;
    if (_code.length != widget.codeLength) {
      setState(() => _error = 'Enter all ${widget.codeLength} digits.');
      _requestKeyboard();
      return;
    }

    final spinTimer = Stopwatch()..start();
    setState(() {
      _verifying = true;
      _error = null;
      _info = null;
      _phase = 'verifying';
    });
    _spin.repeat();
    HapticFeedback.lightImpact();

    bool ok;
    if (widget.onVerify != null) {
      ok = await widget.onVerify!(_code);
    } else {
      ok = await _verifySupabaseOtp(_code);
    }

    if (!mounted) return;

    if (ok) {
      final remainingMs = 600 - spinTimer.elapsedMilliseconds;
      if (remainingMs > 0) {
        await Future<void>.delayed(Duration(milliseconds: remainingMs));
        if (!mounted) return;
      }
      _spin.stop();
      _markVerified();
    } else {
      _spin.stop();
      _textController.clear();
      setState(() {
        _verifying = false;
        _code = '';
        _phase = 'error';
        _error = 'Incorrect or expired code. Please try again.';
      });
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
    } catch (_) {
      return false;
    }
  }

  void _markVerified() {
    if (_didPop) return;
    _focusNode.unfocus();
    setState(() {
      _verifying = false;
      _phase = 'verified';
    });
    _check.forward(from: 0);
    HapticFeedback.mediumImpact();

    // Hold briefly so the full checkmark + halo animation finishes visibly.
    Future<void>.delayed(const Duration(milliseconds: 1100), () {
      if (!mounted || _didPop) return;
      _didPop = true;
      Navigator.of(context).pop(true);
      widget.onVerified(_code);
    });
  }

  Widget _animatedBadge(BuildContext context) {
    final accent = _accent(context);
    final verified = _phase == 'verified';
    final showingError = _phase == 'error';
    final activeColor = verified
        ? FTColors.income
        : showingError
            ? FTColors.expense
            : accent;

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_pulse, _spin, _check]),
        builder: (context, _) {
          final haloScale = verified
              ? 1.0 + Curves.easeOut.transform(_check.value) * 0.48
              : 1.0 + _pulse.value * 0.18;
          final haloOpacity = verified
              ? (1.0 - Curves.easeOut.transform(_check.value)) * 0.60
              : 0.22 + _pulse.value * 0.26;

          return SizedBox(
            width: 104,
            height: 104,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Breathing / expanding glow ring
                Transform.scale(
                  scale: haloScale,
                  child: Container(
                    width: 78,
                    height: 78,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: activeColor.withValues(
                            alpha: (haloOpacity + 0.10).clamp(0.0, 0.85),
                          ),
                          blurRadius: 32,
                          spreadRadius: 7,
                        ),
                      ],
                    ),
                  ),
                ),
                // Rotating sweep arc with subtle track while verifying
                if (_verifying)
                  CustomPaint(
                    size: const Size(88, 88),
                    painter: _VerifyRingPainter(
                      progress: _spin.value,
                      color: Color.lerp(accent, Colors.white, 0.25) ?? accent,
                    ),
                  ),
                // Core glass circle badge
                Transform.scale(
                  scale: verified
                      ? 0.86 +
                          Curves.elasticOut
                                  .transform(_check.value.clamp(0.0, 1.0)) *
                              0.14
                      : 1.0,
                  child: GlassCircle(
                    size: 68,
                    glow: activeColor,
                    child: verified
                        ? CustomPaint(
                            size: const Size(34, 34),
                            painter: _AnimatedCheckPainter(
                              progress: Curves.easeOutCubic.transform(
                                ((_check.value - 0.12) / 0.88).clamp(0.0, 1.0),
                              ),
                              color: FTColors.income,
                            ),
                          )
                        : Icon(
                            showingError
                                ? Icons.priority_high_rounded
                                : Icons.mark_email_read_rounded,
                            color: activeColor,
                            size: 30,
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

  Widget _digitBoxes(BuildContext context) {
    final accent = _accent(context);
    final isDark = _isDark;
    final activeIndex = _code.length < widget.codeLength
        ? _code.length
        : widget.codeLength - 1;
    final showingError = _phase == 'error';
    final verified = _phase == 'verified';

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final available = constraints.maxWidth;
        final rawWidth =
            (available - gap * (widget.codeLength - 1)) / widget.codeLength;
        final boxWidth = rawWidth.clamp(38.0, 52.0);
        final boxHeight = boxWidth * 1.18;

        return SizedBox(
          height: boxHeight,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Animated visual digit boxes
              AnimatedBuilder(
                animation: _pulse,
                builder: (context, _) {
                  final pulse = _pulse.value;
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(widget.codeLength, (i) {
                      final char = i < _code.length ? _code[i] : '';
                      final isActive = !verified &&
                          !_verifying &&
                          i == activeIndex &&
                          _focusNode.hasFocus;
                      final borderColor = verified
                          ? FTColors.income
                          : showingError
                              ? FTColors.expense
                              : isActive
                                  ? Color.lerp(
                                        accent,
                                        Colors.white,
                                        isDark ? 0.25 * pulse : 0.0,
                                      ) ??
                                      accent
                                  : isDark
                                      ? Colors.white.withValues(alpha: 0.22)
                                      : accent.withValues(alpha: 0.24);

                      return Padding(
                        padding: EdgeInsets.only(
                          right: i == widget.codeLength - 1 ? 0 : gap,
                        ),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          width: boxWidth,
                          height: boxHeight,
                          decoration: BoxDecoration(
                            color: verified
                                ? FTColors.income.withValues(
                                    alpha: isDark ? 0.18 : 0.12,
                                  )
                                : isActive
                                    ? accent.withValues(
                                        alpha: isDark
                                            ? 0.18 + 0.08 * pulse
                                            : 0.08 + 0.06 * pulse,
                                      )
                                    : isDark
                                        ? const Color(0xFF151625)
                                            .withValues(alpha: 0.72)
                                        : Colors.white.withValues(alpha: 0.90),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: borderColor,
                              width: isActive || verified || showingError
                                  ? 1.9
                                  : 1.2,
                            ),
                            boxShadow: isActive || verified
                                ? [
                                    BoxShadow(
                                      color: (verified
                                              ? FTColors.income
                                              : accent)
                                          .withValues(
                                        alpha: isDark
                                            ? (verified ? 0.42 : 0.24 + 0.18 * pulse)
                                            : (verified ? 0.26 : 0.14 + 0.12 * pulse),
                                      ),
                                      blurRadius: 14,
                                      spreadRadius: -1,
                                    ),
                                  ]
                                : null,
                          ),
                          child: Center(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 180),
                              transitionBuilder: (child, anim) =>
                                  ScaleTransition(
                                scale: CurvedAnimation(
                                  parent: anim,
                                  curve: Curves.easeOutBack,
                                ),
                                child: FadeTransition(
                                  opacity: anim,
                                  child: child,
                                ),
                              ),
                              child: char.isNotEmpty
                                  ? Text(
                                      char,
                                      key: ValueKey('digit_${i}_$char'),
                                      style: TextStyle(
                                        color: verified
                                            ? FTColors.income
                                            : showingError
                                                ? FTColors.expense
                                                : isDark
                                                    ? Colors.white
                                                    : const Color(0xFF1D1A30),
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    )
                                  : (isActive && _code.length == i
                                      ? Opacity(
                                          key: ValueKey('caret_$i'),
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
                                      : const SizedBox.shrink(
                                          key: ValueKey('empty'),
                                        )),
                            ),
                          ),
                        ),
                      );
                    }),
                  );
                },
              ),
              // Real transparent numeric TextField spanning the full row so
              // tapping any digit box opens the keyboard and accepts autofill/paste.
              Positioned.fill(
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
            ],
          ),
        );
      },
    );
  }

  Widget _buildVerifyButton(BuildContext context) {
    final accent = _accent(context);
    final isDark = _isDark;
    final verified = _phase == 'verified';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      height: 52,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: verified
            ? LinearGradient(
                colors: [
                  FTColors.income.withValues(alpha: 0.92),
                  FTColors.income,
                ],
              )
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [accent, Color.lerp(accent, Colors.black, 0.14)!],
              ),
        boxShadow: [
          BoxShadow(
            color: (verified ? FTColors.income : accent)
                .withValues(alpha: isDark ? 0.42 : 0.28),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: verified ? null : (_verifying ? null : _submitVerify),
          child: Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: _verifying
                  ? const SizedBox(
                      key: ValueKey('btn_loading'),
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : Row(
                      key: ValueKey(verified ? 'btn_verified' : 'btn_verify'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (verified) ...[
                          const Icon(
                            Icons.check_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          verified ? 'Verified' : 'Verify Code',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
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

  @override
  Widget build(BuildContext context) {
    final accent = _accent(context);
    final isDark = _isDark;
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final verified = _phase == 'verified';

    return AuroraScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (_didPop) return;
            _didPop = true;
            Navigator.of(context).pop(false);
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
              child: FadeTransition(
                opacity: _enterFade,
                child: SlideTransition(
                  position: _enterSlide,
                  child: AnimatedBuilder(
                    animation: _shake,
                    builder: (context, child) {
                      final dx = math.sin(_shake.value * math.pi * 8) *
                          7 *
                          (1 - _shake.value);
                      return Transform.translate(
                        offset: Offset(dx, 0),
                        child: child,
                      );
                    },
                    child: GlassCard(
                      blur: false,
                      padding: const EdgeInsets.all(24),
                      borderRadius: BorderRadius.circular(26),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _animatedBadge(context),
                          const SizedBox(height: 12),
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 240),
                            child: Text(
                              verified
                                  ? "You're verified"
                                  : _verifying
                                      ? 'Verifying code…'
                                      : 'Check your inbox',
                              key: ValueKey('title_$_phase'),
                              style: TextStyle(
                                color: onSurface,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            verified
                                ? 'Signing you in to FinTrack…'
                                : 'Enter the ${widget.codeLength}-digit code sent to $_maskedEmail',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: onSurface.withValues(alpha: 0.68),
                            ),
                          ),
                          const SizedBox(height: 24),
                          _digitBoxes(context),
                          const SizedBox(height: 12),
                          TextButton.icon(
                            onPressed: _verifying || verified
                                ? null
                                : _pasteFromClipboard,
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
                          AnimatedSize(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            child: Column(
                              children: [
                                if (_error != null) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: FTColors.expense
                                          .withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: FTColors.expense
                                            .withValues(alpha: 0.35),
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
                                  const SizedBox(height: 8),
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
                          const SizedBox(height: 20),
                          SizedBox(
                            width: double.infinity,
                            child: _buildVerifyButton(context),
                          ),
                          if (widget.onResend != null && !verified) ...[
                            const SizedBox(height: 18),
                            Row(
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
                                  onTap: _resendEnabled && !_resending
                                      ? _handleResend
                                      : null,
                                  child: Text(
                                    _resending
                                        ? 'Sending…'
                                        : _resendEnabled
                                            ? 'Resend code'
                                            : 'Resend in ${_resendSeconds.toString().padLeft(2, '0')}s',
                                    style: TextStyle(
                                      color: _resendEnabled && !_resending
                                          ? accent
                                          : onSurface.withValues(alpha: 0.42),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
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
      ),
    );
  }
}

class _VerifyRingPainter extends CustomPainter {
  final double progress;
  final Color color;

  const _VerifyRingPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(2);
    canvas.drawOval(
      rect,
      Paint()
        ..color = color.withValues(alpha: 0.18)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.0,
    );
    final startAngle = progress * 2 * math.pi;
    canvas.drawArc(
      rect,
      startAngle,
      math.pi * 0.95,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _VerifyRingPainter old) =>
      old.progress != progress || old.color != color;
}

class _AnimatedCheckPainter extends CustomPainter {
  final double progress;
  final Color color;

  const _AnimatedCheckPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final p1 = Offset(size.width * 0.22, size.height * 0.52);
    final p2 = Offset(size.width * 0.42, size.height * 0.72);
    final p3 = Offset(size.width * 0.78, size.height * 0.30);

    final path = Path()..moveTo(p1.dx, p1.dy);
    if (progress < 0.45) {
      final t = progress / 0.45;
      path.lineTo(
        p1.dx + (p2.dx - p1.dx) * t,
        p1.dy + (p2.dy - p1.dy) * t,
      );
    } else {
      path.lineTo(p2.dx, p2.dy);
      final t = ((progress - 0.45) / 0.55).clamp(0.0, 1.0);
      path.lineTo(
        p2.dx + (p3.dx - p2.dx) * t,
        p2.dy + (p3.dy - p2.dy) * t,
      );
    }

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _AnimatedCheckPainter old) =>
      old.progress != progress || old.color != color;
}
