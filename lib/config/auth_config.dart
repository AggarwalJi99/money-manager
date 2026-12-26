import 'package:flutter/material.dart';

/// Central Supabase & Google OAuth configuration.
/// Reads values from --dart-define so the app works in offline/guest mode
/// when keys are omitted. Never put a service_role key or OAuth client secret here.
class AuthConfig {
  static const String supabaseUrl =
      String.fromEnvironment('SUPABASE_URL', defaultValue: '');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');
  static const String googleOAuthClientId =
      String.fromEnvironment('GOOGLE_OAUTH_CLIENT_ID', defaultValue: '');

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty &&
      supabaseAnonKey.isNotEmpty &&
      !supabaseUrl.contains('your-project') &&
      !supabaseAnonKey.contains('your-');

  static bool get isGoogleSignInConfigured =>
      isConfigured && googleOAuthClientId.isNotEmpty;

  static ThemeMode defaultThemeMode = ThemeMode.system;
}
