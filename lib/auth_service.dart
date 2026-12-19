import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/auth_config.dart';

class AuthResult {
  final bool success;
  final String? message;
  final String? error;

  const AuthResult({required this.success, this.message, this.error});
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

  String get statusLabel {
    if (isSignedIn) return userEmail ?? 'Signed in';
    if (isOfflineMode.value) return 'Local / Offline Mode';
    if (!isConfigured) return 'Local Mode';
    return 'Not signed in';
  }

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    isOfflineMode.value = prefs.getBool(_offlinePrefKey) ?? false;

    if (!AuthConfig.isConfigured || _initialized) return;

    try {
      await Supabase.initialize(
        url: AuthConfig.supabaseUrl,
        anonKey: AuthConfig.supabaseAnonKey,
      );
      _initialized = true;
      final auth = Supabase.instance.client.auth;
      currentUser.value = auth.currentUser;
      await _authSub?.cancel();
      _authSub = auth.onAuthStateChange.listen((data) {
        currentUser.value = data.session?.user;
        if (data.session?.user != null) {
          isOfflineMode.value = false;
        }
      });
    } catch (_) {
      _initialized = false;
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

  Future<AuthResult> signIn({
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
        currentUser.value = res.user;
        await clearOfflineFlag();
        return const AuthResult(
          success: true,
          message: 'Signed in successfully.',
        );
      }
      return const AuthResult(
        success: false,
        error: 'Sign in did not complete. Please verify your details.',
      );
    } on AuthException catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.message));
    } catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.toString()));
    }
  }

  Future<AuthResult> signUp({
    required String email,
    required String password,
  }) async {
    if (!isConfigured || !_initialized) {
      return const AuthResult(
        success: false,
        error:
            'Cloud sign-up is not configured yet. Tap Continue Offline to keep using FinTrack locally.',
      );
    }

    try {
      final res = await Supabase.instance.client.auth.signUp(
        email: email.trim(),
        password: password,
      );
      if (res.session != null && res.user != null) {
        currentUser.value = res.user;
        await clearOfflineFlag();
        return const AuthResult(
          success: true,
          message: 'Account created and signed in.',
        );
      }
      if (res.user != null) {
        return const AuthResult(
          success: true,
          message:
              'Account created. Check your email to confirm before signing in.',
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

  Future<AuthResult> resetPassword({required String email}) async {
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
        message: 'Password reset link sent to \${email.trim()}.',
      );
    } on AuthException catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.message));
    } catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.toString()));
    }
  }

  Future<AuthResult> signInWithGoogle() async {
    if (!isConfigured || !_initialized) {
      return const AuthResult(
        success: false,
        error: 'Cloud auth is not configured yet.',
      );
    }

    try {
      final launched = await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google,
      );
      if (launched) {
        return const AuthResult(
          success: true,
          message: 'Complete Google sign-in in your browser.',
        );
      }
      return const AuthResult(
        success: false,
        error: 'Google sign-in could not be opened.',
      );
    } on AuthException catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.message));
    } catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.toString()));
    }
  }

  Future<AuthResult> signOut() async {
    try {
      if (_initialized) {
        await Supabase.instance.client.auth.signOut();
      }
      currentUser.value = null;
      return const AuthResult(success: true, message: 'Signed out.');
    } on AuthException catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.message));
    } catch (e) {
      return AuthResult(success: false, error: _friendlyError(e.toString()));
    }
  }

  String _friendlyError(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('invalid login') ||
        lower.contains('invalid credentials')) {
      return 'Invalid email or password.';
    }
    if (lower.contains('email not confirmed')) {
      return 'Please verify your email address before signing in.';
    }
    if (lower.contains('already registered') || lower.contains('exists')) {
      return 'An account with this email already exists.';
    }
    if (lower.contains('network') || lower.contains('socket')) {
      return 'Network error. Please check your internet connection.';
    }
    return raw.isNotEmpty && raw.length < 120
        ? raw
        : 'Authentication failed. Please try again.';
  }

  void dispose() {
    _authSub?.cancel();
  }
}