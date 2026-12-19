import 'package:flutter/material.dart';

/// Central Supabase configuration. Paste your real URL and anon key here.
/// Until you do, `isConfigured` returns false and the app runs in local mode.
class AuthConfig {
  static const String supabaseUrl = 'https://your-project.supabase.co';
  static const String supabaseAnonKey = 'your-public-anon-key';

  static bool get isConfigured =>
      supabaseUrl.contains('supabase.co') &&
      supabaseAnonKey.isNotEmpty &&
      !supabaseAnonKey.contains('your-');

  static ThemeMode defaultThemeMode = ThemeMode.system;
}