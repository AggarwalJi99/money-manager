import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_theme.dart';
import 'auth_service.dart';
import 'services/sync_service.dart';

/// Full "Account & Profile Details" screen opened from Settings -> Account card.
class AccountProfileDetailsScreen extends StatefulWidget {
  final String? email;
  final String? fullName;
  final String? avatarUrl;
  final String? memberSince;

  const AccountProfileDetailsScreen({
    super.key,
    this.email,
    this.fullName,
    this.avatarUrl,
    this.memberSince,
  });

  @override
  State<AccountProfileDetailsScreen> createState() =>
      _AccountProfileDetailsScreenState();
}

class _AccountProfileDetailsScreenState
    extends State<AccountProfileDetailsScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _budgetController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  static const _goalOptions = [
    'Track daily expenses',
    'Save money',
    'Manage bills',
    'Stay on budget',
  ];
  static const _genderOptions = [
    'Male',
    'Female',
    'Non-binary',
    'Prefer not to say',
  ];

  String? _selectedGoal;
  String _selectedCurrency = 'INR';
  String? _selectedGender;
  String? _avatarUrl;
  String? _avatarImagePath;
  bool _isSaving = false;
  bool _isLoadingProfile = false;
  bool _hasPassword = false;
  List<String> _linkedMethods = const [];

  @override
  void initState() {
    super.initState();
    _nameController.text = widget.fullName ?? '';
    _emailController.text = widget.email ?? AuthService.instance.userEmail ?? '';
    _avatarUrl = widget.avatarUrl ?? AuthService.instance.googlePhotoUrl;
    _loadProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _budgetController.dispose();
    super.dispose();
  }

  Future<void> _loadProfile() async {
    final userId = AuthService.instance.userId;
    if (userId == null) return;

    setState(() => _isLoadingProfile = true);
    try {
      final methods = await AuthService.instance.linkedMethods();
      final hasPw = await AuthService.instance.hasPassword();
      if (mounted) {
        setState(() {
          _linkedMethods = methods;
          _hasPassword = hasPw;
        });
      }

      if (!AuthService.instance.isConfigured) return;

      final profile = await Supabase.instance.client
          .from('profiles')
          .select(
            'full_name, avatar_url, monthly_budget, primary_goal, gender',
          )
          .eq('id', userId)
          .maybeSingle()
          .timeout(const Duration(seconds: 10));

      if (!mounted || profile == null) return;
      setState(() {
        final name = profile['full_name']?.toString().trim();
        if (name != null && name.isNotEmpty) _nameController.text = name;
        final av = profile['avatar_url']?.toString().trim();
        if (av != null && av.isNotEmpty) _avatarUrl = av;
        final budget = profile['monthly_budget'];
        if (budget != null) _budgetController.text = budget.toString();
        final goal = profile['primary_goal']?.toString();
        if (goal != null && _goalOptions.contains(goal)) _selectedGoal = goal;
        // Only INR is unlocked for now; other currencies are marked Coming soon.
        _selectedCurrency = 'INR';
        final gender = profile['gender']?.toString();
        if (gender != null && _genderOptions.contains(gender)) {
          _selectedGender = gender;
        }
      });
    } catch (e) {
      debugPrint('AccountProfileDetails._loadProfile error: $e');
    } finally {
      if (mounted) setState(() => _isLoadingProfile = false);
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 72,
        maxWidth: 480,
      );
      if (picked != null && mounted) {
        setState(() => _avatarImagePath = picked.path);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not pick photo: $e')),
      );
    }
  }

  void _showAvatarOptions() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from Gallery'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _pickImage(ImageSource.gallery);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take Photo'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _pickImage(ImageSource.camera);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _uploadAvatar(String userId) async {
    final path = _avatarImagePath;
    if (path == null) return null;
    final file = File(path);
    if (!await file.exists()) return null;

    final bytes = await file.readAsBytes();
    final storagePath =
        '$userId/avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final storage = Supabase.instance.client.storage.from('avatars');
    await storage.uploadBinary(
      storagePath,
      bytes,
      fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true),
    );
    return storage.getPublicUrl(storagePath);
  }

  Future<void> _saveProfile() async {
    if (_isSaving) return;
    final userId = AuthService.instance.userId;
    if (userId == null) return;

    setState(() => _isSaving = true);
    try {
      String? newAvatarUrl = _avatarUrl;
      if (_avatarImagePath != null) {
        final uploaded = await _uploadAvatar(userId);
        if (uploaded != null) {
          newAvatarUrl = uploaded;
          _avatarImagePath = null;
        }
      }

      final updates = <String, dynamic>{
        'id': userId,
        'full_name': _nameController.text.trim(),
        'currency': 'INR',
        'profile_completed': true,
        'updated_at': DateTime.now().toIso8601String(),
      };
      final budgetParsed = double.tryParse(_budgetController.text.trim());
      if (budgetParsed != null && budgetParsed > 0) {
        updates['monthly_budget'] = budgetParsed;
      }
      if (_selectedGoal != null) updates['primary_goal'] = _selectedGoal;
      if (_selectedGender != null) updates['gender'] = _selectedGender;
      if (newAvatarUrl != null && newAvatarUrl.isNotEmpty) {
        updates['avatar_url'] = newAvatarUrl;
      }

      await Supabase.instance.client.from('profiles').upsert(updates);
      if (!mounted) return;
      setState(() => _avatarUrl = newAvatarUrl);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save profile: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _runManualSync() async {
    final messenger = ScaffoldMessenger.of(context);
    final sync = SyncService.instance;
    final ok = await sync.syncNow();
    if (!mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Cloud data synced.'
              : (sync.lastError.value ?? 'Could not sync.'),
        ),
      ),
    );
  }

  Future<void> _showPasswordDialog() async {
    final newPwCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    bool obscure = true;
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: Text(_hasPassword ? 'Change Password' : 'Set Password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _hasPassword
                    ? 'Choose a new password (at least 6 characters).'
                    : 'Add a password so you can also sign in with email and password on the same account.',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: newPwCtrl,
                obscureText: obscure,
                decoration: InputDecoration(
                  labelText: 'New password',
                  suffixIcon: IconButton(
                    icon: Icon(
                      obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setDialogState(() => obscure = !obscure),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirmCtrl,
                obscureText: obscure,
                decoration: const InputDecoration(
                  labelText: 'Confirm password',
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 8),
                Text(
                  dialogError!,
                  style: const TextStyle(color: FTColors.expense, fontSize: 12),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final pw = newPwCtrl.text;
                final confirm = confirmCtrl.text;
                if (pw.length < 6) {
                  setDialogState(
                    () =>
                        dialogError = 'Password must be at least 6 characters.',
                  );
                  return;
                }
                if (pw != confirm) {
                  setDialogState(() => dialogError = 'Passwords do not match.');
                  return;
                }
                Navigator.pop(dialogCtx);
                final res =
                    await AuthService.instance.updatePassword(password: pw);
                if (!mounted) return;
                if (res.success) {
                  setState(() => _hasPassword = true);
                }
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      res.message ?? res.error ?? 'Password update complete.',
                    ),
                  ),
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    newPwCtrl.dispose();
    confirmCtrl.dispose();
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Sign Out?'),
        content: const Text(
          'Your cloud data stays safe and will reappear when you sign back in. '
          'Local caches on this device will be cleared for privacy.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            style: FilledButton.styleFrom(backgroundColor: FTColors.expense),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final res = await AuthService.instance.signOut();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(res.message ?? res.error ?? 'Signed out.')),
    );
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _showDeleteGuidance() {
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Delete Account'),
        content: const Text(
          'Permanent account deletion removes all cloud records and cannot be undone. '
          'In-app automatic deletion is not enabled in this build because Supabase admin '
          'privileges cannot be stored inside the mobile app.\n\n'
          'To delete your account and cloud data right now, remove the user from your '
          'Supabase Authentication dashboard (linked rows cascade automatically).',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  String _formatSyncTime(DateTime? dt) {
    if (dt == null) return 'Not synced yet';
    final now = DateTime.now();
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ampm = dt.hour < 12 ? 'AM' : 'PM';
    final sameDay =
        dt.year == now.year && dt.month == now.month && dt.day == now.day;
    if (sameDay) return 'Today, $h:$m $ampm';
    return '${dt.day}/${dt.month}/${dt.year}, $h:$m $ampm';
  }

  Widget _buildAvatar(Color accent, bool isDark) {
    Widget initialsFallback() {
      final name = _nameController.text.trim();
      final mail = _emailController.text.trim();
      final letter = name.isNotEmpty
          ? String.fromCharCode(name.runes.first).toUpperCase()
          : (mail.isNotEmpty
              ? String.fromCharCode(mail.runes.first).toUpperCase()
              : '?');
      return Center(
        child: Text(
          letter,
          style: TextStyle(
            fontSize: 40,
            fontWeight: FontWeight.w800,
            color: accent,
          ),
        ),
      );
    }

    Widget img;
    if (_avatarImagePath != null) {
      img = Image.file(
        File(_avatarImagePath!),
        width: 104,
        height: 104,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => initialsFallback(),
      );
    } else if (_avatarUrl != null && _avatarUrl!.isNotEmpty) {
      img = Image.network(
        _avatarUrl!,
        width: 104,
        height: 104,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => initialsFallback(),
      );
    } else {
      img = initialsFallback();
    }

    return Center(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          GlassCircle(
            size: 104,
            glow: accent,
            child: ClipOval(
              child: SizedBox(width: 104, height: 104, child: img),
            ),
          ),
          Positioned(
            bottom: -2,
            right: -2,
            child: Material(
              color: accent,
              shape: const CircleBorder(),
              elevation: 4,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _showAvatarOptions,
                child: const SizedBox(
                  width: 34,
                  height: 34,
                  child: Icon(
                    Icons.camera_alt_rounded,
                    color: Colors.white,
                    size: 17,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSyncCard(Color accent, Color onSurface) {
    final sync = SyncService.instance;
    return AnimatedBuilder(
      animation: Listenable.merge([
        sync.isSyncing,
        sync.pendingCount,
        sync.lastSyncedAt,
        sync.lastError,
        sync.lastErrorIsOffline,
      ]),
      builder: (_, _) {
        final syncing = sync.isSyncing.value;
        final pending = sync.pendingCount.value;
        final err = sync.lastError.value;
        final isOffline = sync.lastErrorIsOffline.value;
        final syncedAt = sync.lastSyncedAt.value;

        final icon = syncing
            ? Icons.sync_rounded
            : (err != null
                ? (isOffline
                    ? Icons.cloud_off_rounded
                    : Icons.error_outline_rounded)
                : Icons.cloud_done_rounded);
        final color = syncing
            ? accent
            : (err != null
                ? (isOffline ? FTColors.warn : FTColors.expense)
                : FTColors.income);
        final label = syncing
            ? 'Syncing…'
            : (err != null
                ? (isOffline ? 'Offline / Timed out' : 'Sync error')
                : 'Synced');

        return GlassCard(
          blur: false,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: color, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: onSurface,
                          ),
                        ),
                        Text(
                          'Last synced: ${_formatSyncTime(syncedAt)}',
                          style: TextStyle(
                            fontSize: 12,
                            color: onSurface.withValues(alpha: 0.58),
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: syncing ? null : _runManualSync,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Sync Now'),
                  ),
                ],
              ),
              if (pending > 0) ...[
                const SizedBox(height: 8),
                Text(
                  '$pending pending local change(s) queued.',
                  style: TextStyle(
                    fontSize: 12,
                    color: onSurface.withValues(alpha: 0.72),
                  ),
                ),
              ],
              if (err != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: color.withValues(alpha: 0.30)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: SelectableText(
                          err,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: onSurface.withValues(alpha: 0.88),
                            height: 1.35,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy error',
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.copy_rounded,
                          size: 16,
                          color: onSurface.withValues(alpha: 0.70),
                        ),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: err));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Sync error copied.'),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _lockedCurrencyRow(String label, Color onSurface, Color accent) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: onSurface.withValues(alpha: 0.45),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: accent.withValues(alpha: 0.30),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 11,
                color: accent.withValues(alpha: 0.85),
              ),
              const SizedBox(width: 4),
              Text(
                'Coming soon',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: accent.withValues(alpha: 0.90),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = theme.colorScheme.primary;
    final onSurface = theme.colorScheme.onSurface;
    final user = AuthService.instance.currentUser.value;
    final emailVerified = user?.emailConfirmedAt != null;

    return AuroraScaffold(
      appBar: AppBar(
        title: const Text('Account & Profile'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 36),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildAvatar(accent, isDark),
            const SizedBox(height: 14),
            Center(
              child: Text(
                _nameController.text.trim().isNotEmpty
                    ? _nameController.text.trim()
                    : (widget.email?.split('@').first ?? 'FinTrack User'),
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: onSurface,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Center(
              child: Text(
                _emailController.text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  color: onSurface.withValues(alpha: 0.62),
                ),
              ),
            ),
            if (widget.memberSince != null) ...[
              const SizedBox(height: 4),
              Center(
                child: Text(
                  'Member since ${widget.memberSince}',
                  style: TextStyle(
                    fontSize: 12,
                    color: onSurface.withValues(alpha: 0.50),
                  ),
                ),
              ),
            ],
            if (_isLoadingProfile) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            const SizedBox(height: 24),
            const Text(
              'Personal Info & Preferences',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            GlassCard(
              blur: false,
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: _nameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Full Name'),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _emailController,
                    readOnly: true,
                    decoration: const InputDecoration(labelText: 'Email'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _budgetController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Monthly Budget (₹)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: ValueKey(_selectedGoal ?? 'none'),
                    initialValue: _selectedGoal,
                    decoration: const InputDecoration(
                      labelText: 'Primary Goal',
                    ),
                    items: _goalOptions
                        .map((g) => DropdownMenuItem(value: g, child: Text(g)))
                        .toList(),
                    onChanged: (v) => setState(() => _selectedGoal = v),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    key: ValueKey(_selectedCurrency),
                    initialValue: _selectedCurrency,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Currency',
                      helperText:
                          'Other currencies are coming soon. Only INR (₹) is unlocked.',
                      helperMaxLines: 2,
                    ),
                    selectedItemBuilder: (context) => const [
                      Text('₹ Indian Rupee', overflow: TextOverflow.ellipsis),
                      Text(r'$ US Dollar', overflow: TextOverflow.ellipsis),
                      Text('€ Euro', overflow: TextOverflow.ellipsis),
                      Text('£ British Pound', overflow: TextOverflow.ellipsis),
                    ],
                    items: [
                      const DropdownMenuItem(
                        value: 'INR',
                        child: Text('₹ Indian Rupee'),
                      ),
                      DropdownMenuItem(
                        value: 'USD',
                        enabled: false,
                        child: _lockedCurrencyRow(
                          r'$ US Dollar',
                          onSurface,
                          accent,
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'EUR',
                        enabled: false,
                        child: _lockedCurrencyRow(
                          '€ Euro',
                          onSurface,
                          accent,
                        ),
                      ),
                      DropdownMenuItem(
                        value: 'GBP',
                        enabled: false,
                        child: _lockedCurrencyRow(
                          '£ British Pound',
                          onSurface,
                          accent,
                        ),
                      ),
                    ],
                    onChanged: (v) {
                      if (v == 'INR') {
                        setState(() => _selectedCurrency = 'INR');
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Gender',
                    style: TextStyle(
                      fontSize: 13,
                      color: onSurface.withValues(alpha: 0.72),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _genderOptions.map((gender) {
                      final selected = _selectedGender == gender;
                      return FilterChip(
                        label: Text(gender),
                        selected: selected,
                        onSelected: (_) => setState(
                          () => _selectedGender = selected ? null : gender,
                        ),
                        checkmarkColor: Colors.white,
                        selectedColor: accent.withValues(alpha: 0.78),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      onPressed: _isSaving ? null : _saveProfile,
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: Colors.white,
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Save Changes'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Sync & Cloud Status',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            _buildSyncCard(accent, onSurface),
            const SizedBox(height: 24),
            const Text(
              'Security',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            GlassCard(
              blur: false,
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      emailVerified
                          ? Icons.verified_rounded
                          : Icons.mark_email_unread_outlined,
                      color: emailVerified ? FTColors.income : FTColors.warn,
                    ),
                    title: const Text('Email Status'),
                    subtitle: Text(
                      emailVerified ? 'Verified' : 'Unverified',
                    ),
                    trailing: _linkedMethods.isEmpty
                        ? null
                        : Text(
                            _linkedMethods
                                .map((m) => m == 'google' ? 'Google' : 'Email')
                                .join(' • '),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: onSurface.withValues(alpha: 0.65),
                            ),
                          ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.lock_outline_rounded),
                    title:
                        Text(_hasPassword ? 'Change Password' : 'Set Password'),
                    subtitle: Text(
                      _hasPassword
                          ? 'Update your email/password login'
                          : 'Add password sign-in to this account',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _showPasswordDialog,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Session',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton.icon(
                onPressed: _confirmSignOut,
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                    color: FTColors.expense.withValues(alpha: 0.55),
                  ),
                  foregroundColor: FTColors.expense,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.logout_rounded),
                label: const Text(
                  'Sign Out',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: TextButton(
                onPressed: _showDeleteGuidance,
                child: Text(
                  'Delete Account',
                  style: TextStyle(
                    color: onSurface.withValues(alpha: 0.55),
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
