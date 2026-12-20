import 'package:flutter/material.dart';
 
import 'app_theme.dart';
import 'auth_service.dart';
import 'widgets/glassy_otp_dialog.dart';

class LoginScreen extends StatefulWidget {
  final VoidCallback? onAuthenticated;
  final bool showCloseButton;

  const LoginScreen({
    super.key,
    this.onAuthenticated,
    this.showCloseButton = false,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isSignUp = false;
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;
  String? _successMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _finish() {
    if (widget.onAuthenticated != null) {
      widget.onAuthenticated!();
      return;
    }
    if (widget.showCloseButton && Navigator.canPop(context)) {
      Navigator.pop(context);
    }
  }

  Future<void> _submit() async {
    setState(() {
      _errorMessage = null;
      _successMessage = null;
    });

    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isLoading = true);
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    final result = _isSignUp
        ? await AuthService.instance.signUp(email: email, password: password)
        : await AuthService.instance.signIn(email: email, password: password);

    if (!mounted) return;
    setState(() => _isLoading = false);

    if (result.success) {
      if (_isSignUp && !AuthService.instance.isSignedIn) {
        setState(() => _successMessage = result.message);
      } else {
        _finish();
      }
    } else {
      setState(() => _errorMessage = result.error ?? 'Something went wrong.');
    }
  }

  /// Send an Email OTP to open the Glassy OTP dialog for sign-in / sign-up.
  Future<void> _handleEmailOtp() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _errorMessage = 'Enter a valid email address to receive a code.';
        _successMessage = null;
      });
      return;
    }
 
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });
 
    final result = await AuthService.instance.signInWithEmailOtp(email: email);
    if (!mounted) return;
    setState(() => _isLoading = false);
 
    if (result.success) {
      // Open the Glassy OTP verification dialog.
      await GlassyOtpDialog.show(
        context,
        email: email,
        codeLength: 6,
        onVerify: (code) async {
          final res = await AuthService.instance.verifyEmailOtp(
            email: email,
            token: code,
          );
          if (!mounted) return res.success;
          if (res.success) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(res.message ?? 'Verified.')),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(res.error ?? 'Verification failed.')),
            );
          }
          return res.success;
        },
        onVerified: (_) {
          if (!mounted) return;
          widget.onAuthenticated?.call();
        },
        onResend: () async {
          final res = await AuthService.instance.resendEmailOtp(email: email);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                res.success
                    ? 'A new code has been sent to $email.'
                    : (res.error ?? 'Could not resend code.'),
              ),
            ),
          );
        },
      );
    } else {
      setState(() => _errorMessage = result.error ?? 'Something went wrong.');
    }
  }
 
  /// Forgot Password recovery via Email OTP (no reset-link flow).
  Future<void> _forgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() {
        _successMessage = null;
        _errorMessage = 'Enter your email address first to recover your account.';
      });
      return;
    }
 
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });
 
    final result = await AuthService.instance.signInWithEmailOtp(email: email);
    if (!mounted) return;
    setState(() => _isLoading = false);
 
    if (result.success) {
      await GlassyOtpDialog.show(
        context,
        email: email,
        codeLength: 6,
        onVerify: (code) async {
          final res = await AuthService.instance.verifyEmailOtp(
            email: email,
            token: code,
          );
          if (!mounted) return res.success;
          if (res.success) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(res.message ?? 'Password recovered.')),
            );
          } else {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(res.error ?? 'Verification failed.')),
            );
          }
          return res.success;
        },
        onVerified: (_) {
          if (!mounted) return;
          // After password recovery via OTP, mark the flow complete.
          widget.onAuthenticated?.call();
        },
        onResend: () async {
          final res = await AuthService.instance.resendEmailOtp(email: email);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                res.success
                    ? 'A new code has been sent to $email.'
                    : (res.error ?? 'Could not resend code.'),
              ),
            ),
          );
        },
      );
    } else {
      setState(() => _errorMessage = result.error ?? 'Something went wrong.');
    }
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });

    final result = await AuthService.instance.signInWithGoogle();
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (result.success) {
        _successMessage = result.message;
      } else {
        _errorMessage = result.error;
      }
    });
  }

  Future<void> _continueOffline() async {
    await AuthService.instance.continueOffline();
    if (!mounted) return;
    _finish();
  }

  Widget _modeToggle(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final onSurface = Theme.of(context).colorScheme.onSurface;

    Widget chip(String label, bool signUpTab) {
      final active = _isSignUp == signUpTab;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_isSignUp == signUpTab) return;
            setState(() {
              _isSignUp = signUpTab;
              _errorMessage = null;
              _successMessage = null;
            });
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: active
                  ? LinearGradient(
                      colors: [
                        Color.lerp(accent, Colors.white, 0.14)!,
                        accent,
                      ],
                    )
                  : null,
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: accent.withValues(alpha: 0.30),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : const [],
            ),
            child: Center(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active
                      ? Colors.white
                      : onSurface.withValues(alpha: 0.65),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: glassRowDecoration(context, 18),
      child: Row(
        children: [
          chip('Sign In', false),
          chip('Create Account', true),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final onSurface = theme.colorScheme.onSurface;
    final isDark = theme.brightness == Brightness.dark;
    final isConfigured = AuthService.instance.isConfigured;

    return AuroraScaffold(
      appBar: widget.showCloseButton
          ? AppBar(
              leading: IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.maybePop(context),
              ),
            )
          : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: accent.withValues(alpha: isDark ? 0.42 : 0.24),
                          blurRadius: 28,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Image.asset(
                        'assets/icon/fintrack_logo.png',
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(
                          color: accent,
                          child: const Icon(
                            Icons.account_balance_wallet_rounded,
                            color: Colors.white,
                            size: 40,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'FinTrack',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      color: onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _isSignUp
                        ? 'Create your account to sync across devices'
                        : 'Sign in to access your account',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: onSurface.withValues(alpha: 0.62),
                    ),
                  ),
                  const SizedBox(height: 22),
                  GlassCard(
                    padding: const EdgeInsets.all(20),
                    borderRadius: BorderRadius.circular(26),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _modeToggle(context),
                          const SizedBox(height: 18),
                          if (!isConfigured) ...[
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: FTColors.info.withValues(
                                  alpha: isDark ? 0.14 : 0.12,
                                ),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: FTColors.info.withValues(alpha: 0.32),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(
                                    Icons.info_outline_rounded,
                                    size: 18,
                                    color: FTColors.info,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Supabase keys are not added yet. You can continue offline — your local data stays safe.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: onSurface.withValues(alpha: 0.85),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],
                          TextFormField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            autofillHints: const [AutofillHints.email],
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              hintText: 'you@example.com',
                              prefixIcon: Icon(Icons.mail_outline_rounded),
                            ),
                            validator: (value) {
                              final v = value?.trim() ?? '';
                              if (v.isEmpty || !v.contains('@')) {
                                return 'Enter a valid email address';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _passwordController,
                            obscureText: _obscurePassword,
                            autofillHints: [
                              _isSignUp
                                  ? AutofillHints.newPassword
                                  : AutofillHints.password,
                            ],
                            decoration: InputDecoration(
                              labelText: 'Password',
                              hintText: 'At least 6 characters',
                              prefixIcon: const Icon(Icons.lock_outline_rounded),
                              suffixIcon: IconButton(
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                            validator: (value) {
                              if ((value ?? '').length < 6) {
                                return 'Password must be at least 6 characters';
                              }
                              return null;
                            },
                          ),
                          if (!_isSignUp)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: _isLoading ? null : _forgotPassword,
                                child: Text(
                                  'Forgot Password?',
                                  style: TextStyle(
                                    color: accent,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            )
                          else
                            const SizedBox(height: 14),
                          if (_errorMessage != null) ...[
                            Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: FTColors.expense.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: FTColors.expense.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                _errorMessage!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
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
                            const SizedBox(height: 12),
                          ],
                          if (_successMessage != null) ...[
                            Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: FTColors.income.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: FTColors.income.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Text(
                                _successMessage!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w500,
                                  color: isDark
                                      ? FTColors.income
                                      : Color.lerp(
                                          FTColors.income,
                                          Colors.black,
                                          0.28,
                                        ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          SizedBox(
                            height: 52,
                            child: FilledButton(
                              onPressed: _isLoading ? null : _submit,
                              style: FilledButton.styleFrom(
                                backgroundColor: accent,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: _isLoading
                                  ? const SizedBox(
                                      width: 22,
                                      height: 22,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2.2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      _isSignUp ? 'Create Account' : 'Sign In',
                                      style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: Divider(
                                  color: onSurface.withValues(alpha: 0.12),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Text(
                                  'or',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: onSurface.withValues(alpha: 0.50),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Divider(
                                  color: onSurface.withValues(alpha: 0.12),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 50,
                            child: OutlinedButton(
                              onPressed: _isLoading ? null : _handleGoogleSignIn,
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(
                                  color: onSurface.withValues(alpha: 0.18),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.16),
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      'G',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: accent,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    'Continue with Google',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          SizedBox(
                            height: 50,
                            child: OutlinedButton(
                              onPressed: _isLoading ? null : _handleEmailOtp,
                              style: OutlinedButton.styleFrom(
                                side: BorderSide(
                                  color: onSurface.withValues(alpha: 0.18),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.mark_email_read_rounded,
                                    size: 20,
                                    color: accent,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    'Sign in with Email OTP',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextButton.icon(
                    onPressed: _isLoading ? null : _continueOffline,
                    icon: Icon(
                      Icons.offline_bolt_outlined,
                      size: 18,
                      color: onSurface.withValues(alpha: 0.72),
                    ),
                    label: Text(
                      'Continue Offline (Local Mode)',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: onSurface.withValues(alpha: 0.78),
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
}
