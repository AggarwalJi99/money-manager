import 'package:flutter/material.dart';

/// Central Supabase configuration.
/// Reads SUPABASE_URL and SUPABASE_ANON_KEY from --dart-define so the app
/// works in offline/guest mode when the keys are omitted. Never use a
/// service_role key here.
class AuthConfig {
  static const String supabaseUrl =
      String.fromEnvironment('SUPABASE_URL', defaultValue: '');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty &&
      supabaseAnonKey.isNotEmpty &&
      !supabaseUrl.contains('your-project') &&
      !supabaseAnonKey.contains('your-');

  static ThemeMode defaultThemeMode = ThemeMode.system;
}