import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_theme.dart';

/// Full-screen Glassy OTP Verification Screen.
///
/// Built as a real route (not a disposable dialog) with an active numeric
/// TextField overlaid on the digit boxes so the Android keyboard opens
/// reliably, paste / SMS-email autofill works, focus restores after switching
/// to Gmail/SMS, and the resend cooldown tracks wall-clock time accurately.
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
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _shake;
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

    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed &&
            mounted &&
            _phase != 'verified') {
          _requestKeyboard();
        }
      });

    _startResendCountdown();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _requestKeyboard();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _syncCountdownFromClock();
      if (_phase != 'verified' && !_verifying) {
        Future<void>.delayed(const Duration(milliseconds: 120), () {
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
    _resendTimer?.cancel();
    _shake.dispose();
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

    setState(() {
      _verifying = true;
      _error = null;
      _info = null;
      _phase = 'verifying';
    });
    HapticFeedback.lightImpact();

    bool ok;
    if (widget.onVerify != null) {
      ok = await widget.onVerify!(_code);
    } else {
      ok = await _verifySupabaseOtp(_code);
    }

    if (!mounted) return;
    if (ok) {
      _markVerified();
    } else {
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
    HapticFeedback.mediumImpact();

    Future<void>.delayed(const Duration(milliseconds: 650), () {
      if (!mounted || _didPop) return;
      _didPop = true;
      Navigator.of(context).pop(true);
      widget.onVerified(_code);
    });
  }

  Widget _digitBoxes(BuildContext context) {
    final accent = _accent(context);
    final isDark = _isDark;
    final activeIndex = _code.length.clamp(0, widget.codeLength - 1);
    final showingError = _phase == 'error';
    final verified = _phase == 'verified';

    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        final available = constraints.maxWidth;
        final rawWidth = (available - gap * (widget.codeLength - 1)) / widget.codeLength;
        final boxWidth = rawWidth.clamp(38.0, 52.0);
        final boxHeight = boxWidth * 1.18;

        return SizedBox(
          height: boxHeight,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Visual digit boxes
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(widget.codeLength, (i) {
                  final char = i < _code.length ? _code[i] : '';
                  final isActive = !verified && !_verifying && i == activeIndex && _focusNode.hasFocus;
                  final borderColor = verified
                      ? FTColors.income
                      : showingError
                          ? FTColors.expense
                          : isActive
                              ? accent
                              : isDark
                                  ? Colors.white.withValues(alpha: 0.22)
                                  : accent.withValues(alpha: 0.24);

                  return Padding(
                    padding: EdgeInsets.only(right: i == widget.codeLength - 1 ? 0 : gap),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: boxWidth,
                      height: boxHeight,
                      decoration: BoxDecoration(
                        color: verified
                            ? FTColors.income.withValues(alpha: isDark ? 0.16 : 0.10)
                            : isActive
                                ? accent.withValues(alpha: isDark ? 0.20 : 0.10)
                                : isDark
                                    ? const Color(0xFF151625).withValues(alpha: 0.72)
                                    : Colors.white.withValues(alpha: 0.90),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: borderColor,
                          width: isActive || verified || showingError ? 1.8 : 1.2,
                        ),
                        boxShadow: isActive || verified
                            ? [
                                BoxShadow(
                                  color: (verified ? FTColors.income : accent)
                                      .withValues(alpha: isDark ? 0.34 : 0.20),
                                  blurRadius: 14,
                                  spreadRadius: -2,
                                ),
                              ]
                            : null,
                      ),
                      child: Center(
                        child: Text(
                          char,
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
                        ),
                      ),
                    ),
                  );
                }),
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
                  maxLength: widget.codeLength,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(widget.codeLength),
                  ],
                  style: const TextStyle(color: Colors.transparent, fontSize: 1),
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
      duration: const Duration(milliseconds: 260),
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
            child: _verifying
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: Colors.white,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (verified) ...[
                        const Icon(Icons.check_rounded, color: Colors.white, size: 20),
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
              child: AnimatedBuilder(
                animation: _shake,
                builder: (context, child) {
                  final dx = math.sin(_shake.value * math.pi * 8) *
                      6 *
                      (1 - _shake.value);
                  return Transform.translate(offset: Offset(dx, 0), child: child);
                },
                child: GlassCard(
                  padding: const EdgeInsets.all(24),
                  borderRadius: BorderRadius.circular(26),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GlassCircle(
                        size: 62,
                        glow: verified ? FTColors.income : accent,
                        child: Icon(
                          verified
                              ? Icons.check_circle_rounded
                              : Icons.mark_email_read_rounded,
                          color: verified ? FTColors.income : accent,
                          size: 30,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        verified ? "You're verified" : 'Check your inbox',
                        style: TextStyle(
                          color: onSurface,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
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
                        onPressed: _verifying || verified ? null : _pasteFromClipboard,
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
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: FTColors.expense.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: FTColors.expense.withValues(alpha: 0.35),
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
    );
  }
}
