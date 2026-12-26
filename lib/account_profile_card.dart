import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Sleek tappable glassmorphic profile card for Settings -> Account.
///
/// Displays a circular photo or initials-gradient avatar, single-line bold
/// name & email with ellipsis, compact provider pill (Google / Email), and
/// a right chevron opening the full Account & Profile Details screen.
class AccountProfileCard extends StatelessWidget {
  final String? email;
  final String? fullName;
  final String? avatarUrl;
  final String? provider; // 'google' or 'email'
  final VoidCallback onTap;

  const AccountProfileCard({
    super.key,
    this.email,
    this.fullName,
    this.avatarUrl,
    this.provider,
    required this.onTap,
  });

  String _initials() {
    final name = fullName?.trim() ?? '';
    if (name.isNotEmpty) {
      final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
      if (parts.length >= 2) {
        final a = String.fromCharCode(parts[0].runes.first);
        final b = String.fromCharCode(parts[1].runes.first);
        return '$a$b'.toUpperCase();
      }
      return String.fromCharCode(parts[0].runes.first).toUpperCase();
    }
    final mail = email?.trim() ?? '';
    if (mail.isNotEmpty) {
      return String.fromCharCode(mail.runes.first).toUpperCase();
    }
    return '?';
  }

  Widget _buildInitials(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final colors = isDark
        ? const [Color(0xFF8B5CF6), Color(0xFF6366F1)]
        : const [Color(0xFF8B5CF6), Color(0xFFEC4899)];
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        _initials(),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 19,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  Widget _buildAvatar(BuildContext context) {
    final url = avatarUrl?.trim() ?? '';
    if (url.isEmpty) return _buildInitials(context);

    return ClipOval(
      child: Image.network(
        url,
        width: 52,
        height: 52,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _buildInitials(context),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final onSurface = theme.colorScheme.onSurface;
    final isGoogle = provider?.toLowerCase() == 'google';

    final displayName = (fullName?.trim().isNotEmpty == true)
        ? fullName!.trim()
        : (email?.split('@').first ?? 'FinTrack User');

    return GlassCard(
      blur: false,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Row(
        children: [
          _buildAvatar(context),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  email ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: onSurface.withValues(alpha: 0.62),
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: accent.withValues(alpha: isDark ? 0.30 : 0.20),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isGoogle)
                        Text(
                          'G',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: accent,
                          ),
                        )
                      else
                        Icon(
                          Icons.email_outlined,
                          size: 12,
                          color: accent,
                        ),
                      const SizedBox(width: 5),
                      Text(
                        isGoogle ? 'Google' : 'Email',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            Icons.chevron_right_rounded,
            size: 22,
            color: onSurface.withValues(alpha: 0.45),
          ),
        ],
      ),
    );
  }
}
