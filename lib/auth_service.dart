import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/auth_config.dart';
import 'services/sync_service.dart';

class AuthResult {
  final bool success;
  final String? message;
  final String? error;
  final bool needsEmailVerification;

  const AuthResult({
    required this.success,
    this.message,
    this.error,
    this.needsEmailVerification = false,
  });
}

class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();
  static const String _offlinePrefKey = 'auth_offline_mode';

  bool _initialized = false;
  StreamSubscription<AuthState>? _authSub;

  final ValueNotifier<User?> currentUser = ValueNotifier<User?>(null);
  final ValueNotifier<bool> isOfflineMode = ValueNotifier<bool>(false);

  bool get isConfigured => AuthConfig.isConfigured;
  bool get isInitialized => _initialized;
  bool get isSignedIn => currentUser.value != null;
  String? get userEmail => currentUser.value?.email;
  String? get userId => currentUser.value?.id;

  String? get googleDisplayName {
    final meta = currentUser.value?.userMetadata;
    if (meta == null) return null;
    final name = (meta['full_name'] ?? meta['name'])?.toString().trim();
    return (name != null && name.isNotEmpty) ? name : null;
  }

  String? get googlePhotoUrl {
    final meta = currentUser.value?.userMetadata;
    if (meta == null) return null;
    final url = (meta['avatar_url'] ?? meta['picture'])?.toString().trim();
    return (url != null && url.isNotEmpty) ? url : null;
  }

  String get primaryProvider {
    final user = currentUser.value;
    if (user == null) return 'email';
    final appMetaProvider =
        user.appMetadata['provider']?.toString().toLowerCase();
    if (appMetaProvider == 'google') return 'google';
    final providers = user.appMetadata['providers'];
    if (providers is List &&
        providers.any((p) => p.toString().toLowerCase() == 'google')) {
      return 'google';
    }
    return 'email';
  }

  String get statusLabel {
    if (isSignedIn) return userEmail ?? 'Signed in';
    if (isOfflineMode.value) return 'Local / Offline Mode';
    if (!isConfigured) return 'Local Mode';
    return 'Not signed in';
  }

  void _activateSignedInUser(User user) {
    // Bind SyncService synchronously before notifying listeners so Account &
    // Profile -> Sync Now never sees a null userId right after sign-in.
    if (SyncService.instance.currentUserId != user.id) {
      unawaited(SyncService.instance.onUserSignedIn(user.id));
    }
    currentUser.value = user;
  }

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    isOfflineMode.value = prefs.getBool(_offlinePrefKey) ?? false;

    if (_initialized) return;

    if (!AuthConfig.isConfigured) {
      SyncService.instance.markSupabaseReady(false);
      _initialized = true;
      return;
    }

    try {
      await Supabase.initialize(
        url: AuthConfig.supabaseUrl,
        anonKey: AuthConfig.supabaseAnonKey,
      );
      _initialized = true;
      SyncService.instance.markSupabaseReady(true);

      final auth = Supabase.instance.client.auth;
      currentUser.value = auth.currentUser;
      if (auth.currentUser != null) {
        isOfflineMode.value = false;
        unawaited(SyncService.instance.onUserSignedIn(auth.currentUser!.id));
      }

      await _authSub?.cancel();
      _authSub = auth.onAuthStateChange.listen((data) {
        final sessionUser = data.session?.user;
        if (sessionUser != null) {
          isOfflineMode.value = false;
          // Compare against SyncService.currentUserId (not prev currentUser)
          // because interactive sign-in updates currentUser before this stream fires.
          if (SyncService.instance.currentUserId != sessionUser.id) {
            unawaited(SyncService.instance.onUserSignedIn(sessionUser.id));
          }
          currentUser.value = sessionUser;
        } else if (data.event == AuthChangeEvent.signedOut) {
          currentUser.value = null;
        }
      });
    } catch (e) {
      debugPrint('AuthService.initialize error: $e');
      _initialized = false;
      SyncService.instance.markSupabaseReady(false);
    }
  }

  /// Email + Password Sign In (Netflix / Amazon / Google style).
  Future<AuthResult> signInWithPassword({
    required String email,
    required String password,
  }) async {
    if (!isConfigured || !_initialized) {
      return const AuthResult(
        success: false,
        error:
            'Cloud sign-in is not configured yet. Tap Continue Offline to keep using FinTrack locally.',
      );
    }

    try {
      final res = await Supabase.instance.client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      if (res.user != null) {
        _activateSignedInUser(res.user!);
        await clearOfflineFlag();
        return const AuthResult(
          success: true,
          message: 'Signed in successfully.',
        );
      }
      return const AuthResult(
        success: false,
        error: 'Sign in failed. Please check your credentials.',
      );
    } on AuthException catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.message));
    } catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.toString()));
    }
  }

  /// Email + Password Account Creation.
  /// If Supabase email confirmation is enabled, returns needsEmailVerification = true
  /// so the caller opens GlassyOtpScreen for 6-digit verification.
  Future<AuthResult> signUpWithPassword({
    required String email,
    required String password,
  }) async {
    if (!isConfigured || !_initialized) {
      return const AuthResult(
        success: false,
        error:
            'Cloud sign-in is not configured yet. Tap Continue Offline to keep using FinTrack locally.',
      );
    }

    try {
      final res = await Supabase.instance.client.auth.signUp(
        email: email.trim(),
        password: password,
      );

      if (res.session != null && res.user != null) {
        _activateSignedInUser(res.user!);
        await clearOfflineFlag();
        return const AuthResult(
          success: true,
          message: 'Account created and signed in.',
          needsEmailVerification: false,
        );
      }

      if (res.user != null) {
        return AuthResult(
          success: true,
          message: 'Verification code sent to ${email.trim()}.',
          needsEmailVerification: true,
        );
      }

      return const AuthResult(
        success: false,
        error: 'Could not create account. Please try again.',
      );
    } on AuthException catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.message));
    } catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.toString()));
    }
  }

  /// Passwordless Email OTP sign-in / sign-up. Sends a 6-digit code to the email.
  Future<AuthResult> signInWithEmailOtp({required String email}) async {
    if (!isConfigured || !_initialized) {
      return const AuthResult(
        success: false,
        error:
            'Cloud sign-in is not configured yet. Tap Continue Offline to keep using FinTrack locally.',
      );
    }

    try {
      await Supabase.instance.client.auth.signInWithOtp(
        email: email.trim(),
        shouldCreateUser: true,
      );
      return AuthResult(
        success: true,
        message: 'A verification code has been sent to ${email.trim()}.',
      );
    } on AuthException catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.message));
    } catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.toString()));
    }
  }

  /// Verify an Email OTP code (handles both passwordless login and signup confirmation).
  Future<AuthResult> verifyEmailOtp({
    required String email,
    required String token,
    bool isSignup = false,
  }) async {
    if (!isConfigured || !_initialized) {
      return const AuthResult(
        success: false,
        error: 'Cloud auth is not configured yet.',
      );
    }

    final cleanEmail = email.trim();
    final cleanToken = token.trim();
    final auth = Supabase.instance.client.auth;

    try {
      AuthResponse res;
      if (isSignup) {
        try {
          res = await auth.verifyOTP(
            type: OtpType.signup,
            email: cleanEmail,
            token: cleanToken,
          );
        } on AuthException {
          res = await auth.verifyOTP(
            type: OtpType.email,
            email: cleanEmail,
            token: cleanToken,
          );
        }
      } else {
        res = await auth.verifyOTP(
          type: OtpType.email,
          email: cleanEmail,
          token: cleanToken,
        );
      }

      final user = res.user ?? auth.currentUser;
      if (user != null) {
        _activateSignedInUser(user);
        await clearOfflineFlag();
        return const AuthResult(
          success: true,
          message: 'Email verified and signed in.',
        );
      }
      return const AuthResult(
        success: false,
        error: 'Code accepted, but no session started. Please sign in.',
      );
    } on AuthException catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.message));
    } catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.toString()));
    }
  }

  /// Resend an Email OTP code (signup uses resend(), passwordless uses signInWithOtp()).
  Future<AuthResult> resendEmailOtp({
    required String email,
    bool isSignup = false,
  }) async {
    if (!isConfigured || !_initialized) {
      return const AuthResult(
        success: false,
        error: 'Cloud auth is not configured yet.',
      );
    }

    final cleanEmail = email.trim();
    try {
      if (isSignup) {
        await Supabase.instance.client.auth.resend(
          type: OtpType.signup,
          email: cleanEmail,
        );
      } else {
        await Supabase.instance.client.auth.signInWithOtp(
          email: cleanEmail,
          shouldCreateUser: true,
        );
      }
      return AuthResult(
        success: true,
        message: 'A new code has been sent to $cleanEmail.',
      );
    } on AuthException catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.message));
    } catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.toString()));
    }
  }

  /// Set or change password on the SAME user.id (lets Google/OTP users add a password too).
  Future<AuthResult> updatePassword({required String password}) async {
    if (!isConfigured || !_initialized) {
      return const AuthResult(
        success: false,
        error: 'Cloud auth is not configured yet.',
      );
    }
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      return const AuthResult(
        success: false,
        error: 'You must be signed in to set a password.',
      );
    }

    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: password),
      );
      return const AuthResult(
        success: true,
        message: 'Password updated on your account.',
      );
    } on AuthException catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.message));
    } catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.toString()));
    }
  }

  /// Linked auth provider names (e.g. 'google', 'email').
  Future<List<String>> linkedMethods() async {
    if (!isConfigured || !_initialized) return const [];
    try {
      final user = Supabase.instance.client.auth.currentUser;
      if (user == null) return const [];
      final identities = user.identities ?? const [];
      return identities.map((i) => i.provider.toLowerCase()).toSet().toList();
    } catch (_) {
      return const [];
    }
  }

  Future<bool> hasPassword() async {
    final methods = await linkedMethods();
    return methods.contains('email');
  }

  /// Native Android Google Sign-In + Supabase signInWithIdToken.
  /// Requires GOOGLE_OAUTH_CLIENT_ID (the Web application OAuth Client ID)
  /// passed via --dart-define so Android returns a valid ID token.
  Future<AuthResult> signInWithGoogle() async {
    if (!isConfigured || !_initialized) {
      return const AuthResult(
        success: false,
        error: 'Cloud auth is not configured yet.',
      );
    }

    if (AuthConfig.googleOAuthClientId.isEmpty) {
      return const AuthResult(
        success: false,
        error:
            'Google Sign-In is missing its Web Client ID in this build. Please use Email/Password or Email OTP.',
      );
    }

    try {
      final googleSignIn = GoogleSignIn(
        serverClientId: AuthConfig.googleOAuthClientId,
        scopes: const ['email', 'profile'],
      );
      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) {
        return const AuthResult(
          success: false,
          error: 'Google sign-in was cancelled.',
        );
      }

      final googleAuth = await googleUser.authentication;
      final idToken = googleAuth.idToken;
      if (idToken == null || idToken.isEmpty) {
        return const AuthResult(
          success: false,
          error:
              'Could not obtain Google ID token. Check OAuth Web Client ID and SHA-1.',
        );
      }

      final res = await Supabase.instance.client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
        accessToken: googleAuth.accessToken,
      );

      if (res.user != null) {
        _activateSignedInUser(res.user!);
        await clearOfflineFlag();
        return const AuthResult(
          success: true,
          message: 'Signed in with Google.',
        );
      }
      return const AuthResult(
        success: false,
        error: 'Google sign-in failed.',
      );
    } on AuthException catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.message));
    } catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.toString()));
    }
  }

  /// Forgot Password: sends a password reset link via Supabase.
  Future<AuthResult> forgotPassword({required String email}) async {
    if (!isConfigured || !_initialized) {
      return const AuthResult(
        success: false,
        error: 'Cloud auth is not configured yet.',
      );
    }

    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(email.trim());
      return AuthResult(
        success: true,
        message: 'A password reset link has been sent to ${email.trim()}.',
      );
    } on AuthException catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.message));
    } catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.toString()));
    }
  }

  Future<void> continueOffline() async {
    isOfflineMode.value = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_offlinePrefKey, true);
  }

  Future<void> clearOfflineFlag() async {
    isOfflineMode.value = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_offlinePrefKey, false);
  }

  /// Full Sign Out: clears Supabase & Google sessions, offline flag, and scoped local cache.
  Future<AuthResult> signOut() async {
    final outgoingUserId = currentUser.value?.id;
    String? signOutWarning;

    if (isConfigured && _initialized) {
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (e) {
        signOutWarning = _friendlyError(e.toString());
      }
    }

    try {
      await GoogleSignIn().signOut();
    } catch (_) {
      // Safe to ignore when user didn't sign in via Google.
    }

    currentUser.value = null;
    isOfflineMode.value = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_offlinePrefKey, false);
    await SyncService.instance.clearSignedInUser(outgoingUserId);

    if (signOutWarning != null) {
      return AuthResult(
        success: true,
        message: 'Signed out locally. ($signOutWarning)',
      );
    }
    return const AuthResult(
      success: true,
      message: 'Signed out. Your cloud data is safe.',
    );
  }

  String _friendlyError(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('invalid login') ||
        lower.contains('invalid credentials')) {
      return 'Invalid email or password.';
    }
    if (lower.contains('email not confirmed')) {
      return 'Please verify your email first (check your inbox or use Sign in with Email OTP).';
    }
    if (lower.contains('already registered') ||
        lower.contains('user already exists')) {
      return 'An account with this email already exists. Try Sign In instead.';
    }
    if (lower.contains('network') ||
        lower.contains('socket') ||
        lower.contains('failed host lookup')) {
      return 'Network error. Please check your internet connection.';
    }
    if (lower.contains('rate') || lower.contains('too many requests')) {
      return 'Too many attempts. Please wait a minute and try again.';
    }
    if (lower.contains('expired') ||
        (lower.contains('invalid') && lower.contains('otp'))) {
      return 'Invalid or expired code. Please request a new one.';
    }
    return raw.isNotEmpty && raw.length < 140
        ? raw
        : 'Authentication failed. Please try again.';
  }

  void dispose() {
    _authSub?.cancel();
  }
}
