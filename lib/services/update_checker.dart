import 'dart:ui' show ImageFilter;
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

/// Minimal in-app update checker for FinTrack.
///
/// Checks the latest GitHub release for AggarwalJi99/money-manager, compares
/// the semantic version tag against the installed version, and offers a subtle
/// once-per-version update banner on Home plus a "Check for Updates" row in
/// Settings. All network calls are wrapped in try/catch and silently no-op
/// offline or when no releases exist.
class UpdateChecker {
  UpdateChecker._();
  static final UpdateChecker instance = UpdateChecker._();

  static const _repo = 'AggarwalJi99/money-manager';
  static const _apiUrl =
      'https://api.github.com/repos/$_repo/releases/latest';

  /// Last version for which a banner was shown (persisted so it shows once).
  String? _shownVersion;

  /// Installed app version (e.g. "1.0.0").
  Future<String> _installedVersion() async {
    final info = await PackageInfo.fromPlatform();
    return info.version;
  }

  /// Parse a tag like "v1.0.0" -> [1, 0, 0]. Returns [0,0,0] on failure.
  List<int> _parse(String tag) {
    final t = tag.startsWith('v') ? tag.substring(1) : tag;
    final parts = t.split('.');
    return [
      int.tryParse(parts.elementAtOrNull(0) ?? '0') ?? 0,
      int.tryParse(parts.elementAtOrNull(1) ?? '0') ?? 0,
      int.tryParse(parts.elementAtOrNull(2) ?? '0') ?? 0,
    ];
  }

  bool _isNewer(String remote, String local) {
    final r = _parse(remote);
    final l = _parse(local);
    for (var i = 0; i < 3; i++) {
      if (r[i] > l[i]) return true;
      if (r[i] < l[i]) return false;
    }
    return false;
  }

  /// Fetch the latest release info. Returns null offline / no releases / error.
  Future<Map<String, dynamic>?> _fetchLatest() async {
    try {
      final response = await http.get(
        Uri.parse(_apiUrl),
        headers: {'Accept': 'application/vnd.github+json'},
      ).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      return jsonDecode(response.body) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  /// Returns the latest release info if an update is available, else null.
  Future<Map<String, dynamic>?> checkForUpdate() async {
    try {
      final local = await _installedVersion();
      final latest = await _fetchLatest();
      if (latest == null) return null;
      final tag = (latest['tag_name'] as String?) ?? '';
      if (tag.isEmpty || !_isNewer(tag, local)) return null;
      return {
        'tag': tag,
        'name': latest['name'] ?? tag,
        'body': latest['body'] ?? '',
        'html_url': latest['html_url'] as String? ?? '',
        'assets': latest['assets'] as List? ?? const [],
      };
    } catch (_) {
      return null;
    }
  }

  /// Find the .apk asset download URL from the release.
  Future<String?> apkDownloadUrl(Map<String, dynamic> release) async {
    final assets = release['assets'] as List? ?? const [];
    for (final a in assets) {
      final name = (a['name'] as String?) ?? '';
      if (name.endsWith('.apk')) {
        return a['browser_download_url'] as String?;
      }
    }
    return null;
  }

  /// Show a subtle once-per-version update banner on Home.
  Widget maybeShowBanner(BuildContext context, VoidCallback onUpdateAvailable) {
    return FutureBuilder<Map<String, dynamic>?>(
      future: checkForUpdate(),
      builder: (context, snapshot) {
        final release = snapshot.data;
        if (release == null) return const SizedBox.shrink();
        final tag = release['tag'] as String? ?? '';
        if (_shownVersion == tag) return const SizedBox.shrink();
        _shownVersion = tag;

        final accent = Theme.of(context).colorScheme.primary;
        final isDark = Theme.of(context).brightness == Brightness.dark;

        return GlassCardBlur(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.cloud_download_outlined,
                    color: accent, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Update available: $tag',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : const Color(0xFF1D1A30),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        (release['body'] as String? ?? '')
                            .split('\n')
                            .first,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: isDark
                              ? const Color(0xFFA5A5BC)
                              : const Color(0xFF5F5D78),
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.tonal(
                  onPressed: () async {
                    _shownVersion = tag;
                    onUpdateAvailable();
                  },
                  child: const Text('Download'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Open the APK download URL in the browser (no REQUEST_INSTALL_PACKAGES
  /// needed; the user handles the install manually).
  Future<void> openUpdate(BuildContext context,
      {required Map<String, dynamic> release}) async {
    final url = await apkDownloadUrl(release);
    if (url == null || url.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No APK asset found in this release.')),
        );
      }
      return;
    }
    final uri = Uri.parse(url);
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open the download link.')),
        );
      }
    }
  }
}

/// Reusable frosted card for the update banner (keeps banner styling in one
/// place without importing app_theme.dart into this service).
class GlassCardBlur extends StatelessWidget {
  final Widget child;
  const GlassCardBlur({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isDark
            ? const Color(0xFF1A1B29).withValues(alpha: 0.7)
            : Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withValues(alpha: isDark ? 0.10 : 0.25),
          width: 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: child,
        ),
      ),
    );
  }
}