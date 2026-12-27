import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_theme.dart';
import 'auth_service.dart';
import 'services/sync_service.dart';

/// One-time "Complete Your Profile" onboarding screen.
///
/// Shown after sign-in when profile_completed is false. Pre-fills Google name
/// and photo when available, uploads avatars under '<uid>/avatar_<ts>.jpg'
/// using uploadBinary() to match Supabase Storage RLS, and lets users skip.
class CompleteProfileScreen extends StatefulWidget {
  final String? googleDisplayName;
  final String? googlePhotoUrl;
  final VoidCallback? onProfileCompleted;
  final VoidCallback? onSkip;

  const CompleteProfileScreen({
    super.key,
    this.googleDisplayName,
    this.googlePhotoUrl,
    this.onProfileCompleted,
    this.onSkip,
  });

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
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
  String? _avatarImagePath;
  bool _removedGooglePhoto = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _nameController.text = widget.googleDisplayName ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _budgetController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 72,
        maxWidth: 480,
      );
      if (picked != null && mounted) {
        setState(() {
          _avatarImagePath = picked.path;
          _removedGooglePhoto = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not pick photo: $e')),
      );
    }
  }

  void _showAvatarSheet() {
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
            ListTile(
              leading: const Icon(Icons.person_outline_rounded),
              title: const Text('Use Initials Instead'),
              onTap: () {
                Navigator.pop(sheetCtx);
                setState(() {
                  _avatarImagePath = null;
                  _removedGooglePhoto = true;
                });
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _markCompletedAndFinish() async {
    final userId = AuthService.instance.userId;
    if (userId != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(SyncService.scopedKey('profile_completed', userId), true);
    }
    if (!mounted) return;
    if (widget.onProfileCompleted != null) {
      widget.onProfileCompleted!();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _skip() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      final userId = AuthService.instance.userId;
      if (userId != null && AuthService.instance.isConfigured) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(
          SyncService.scopedKey('profile_completed', userId),
          true,
        );
        try {
          await Supabase.instance.client.from('profiles').upsert({
            'id': userId,
            if (_nameController.text.trim().isNotEmpty)
              'full_name': _nameController.text.trim(),
            'currency': 'INR',
            'profile_completed': true,
            'updated_at': DateTime.now().toIso8601String(),
          });
        } catch (e) {
          debugPrint('Skip profile upsert warning: $e');
        }
      }
      if (!mounted) return;
      if (widget.onSkip != null) {
        widget.onSkip!();
      } else if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _saveProfile() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (_isSaving) return;

    setState(() => _isSaving = true);

    try {
      final userId = AuthService.instance.userId;
      if (userId == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please sign in first.')),
          );
        }
        return;
      }

      final supabase = Supabase.instance.client;
      final updates = <String, dynamic>{
        'id': userId,
        'full_name': _nameController.text.trim(),
        'currency': 'INR',
        'profile_completed': true,
        'updated_at': DateTime.now().toIso8601String(),
      };

      final budgetText = _budgetController.text.trim();
      if (budgetText.isNotEmpty) {
        final parsed = double.tryParse(budgetText);
        if (parsed != null && parsed > 0) {
          updates['monthly_budget'] = parsed;
        }
      }
      if (_selectedGoal != null && _selectedGoal!.isNotEmpty) {
        updates['primary_goal'] = _selectedGoal;
      }
      if (_selectedGender != null && _selectedGender!.isNotEmpty) {
        updates['gender'] = _selectedGender;
      }

      if (_avatarImagePath != null) {
        final file = File(_avatarImagePath!);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          // Must start with '<uid>/' to match Supabase Storage RLS folder check.
          final storagePath =
              '$userId/avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';
          await supabase.storage.from('avatars').uploadBinary(
                storagePath,
                bytes,
                fileOptions: const FileOptions(
                  contentType: 'image/jpeg',
                  upsert: true,
                ),
              );
          updates['avatar_url'] =
              supabase.storage.from('avatars').getPublicUrl(storagePath);
        }
      } else if (!_removedGooglePhoto &&
          widget.googlePhotoUrl != null &&
          widget.googlePhotoUrl!.isNotEmpty) {
        updates['avatar_url'] = widget.googlePhotoUrl;
      }

      await supabase.from('profiles').upsert(updates);
      await _markCompletedAndFinish();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save profile: $e')),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Widget _buildAvatarPreview(Color accent, bool isDark) {
    Widget fallbackIcon() {
      final name = _nameController.text.trim();
      if (name.isNotEmpty) {
        return Text(
          String.fromCharCode(name.runes.first).toUpperCase(),
          style: TextStyle(
            fontSize: 42,
            fontWeight: FontWeight.w800,
            color: accent,
          ),
        );
      }
      return Icon(
        Icons.person_outline_rounded,
        size: 56,
        color: isDark ? Colors.white60 : Colors.grey.shade600,
      );
    }

    Widget image;
    if (_avatarImagePath != null) {
      image = Image.file(
        File(_avatarImagePath!),
        width: 112,
        height: 112,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Center(child: fallbackIcon()),
      );
    } else if (!_removedGooglePhoto &&
        widget.googlePhotoUrl != null &&
        widget.googlePhotoUrl!.isNotEmpty) {
      image = Image.network(
        widget.googlePhotoUrl!,
        width: 112,
        height: 112,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => Center(child: fallbackIcon()),
      );
    } else {
      image = Center(child: fallbackIcon());
    }

    return Center(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          GlassCircle(
            size: 112,
            glow: accent,
            child: ClipOval(child: SizedBox(width: 112, height: 112, child: image)),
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
                onTap: _isSaving ? null : _showAvatarSheet,
                child: const SizedBox(
                  width: 38,
                  height: 38,
                  child: Icon(Icons.edit_rounded, color: Colors.white, size: 19),
                ),
              ),
            ),
          ),
        ],
      ),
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

    return AuroraScaffold(
      appBar: AppBar(
        title: const Text('Complete Your Profile'),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : _skip,
            child: Text(
              'Skip',
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: GlassCard(
                padding: const EdgeInsets.all(22),
                borderRadius: BorderRadius.circular(26),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildAvatarPreview(accent, isDark),
                      const SizedBox(height: 10),
                      Center(
                        child: Text(
                          'Personalise your FinTrack account',
                          style: TextStyle(
                            fontSize: 13,
                            color: onSurface.withValues(alpha: 0.62),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      const Text(
                        'Full Name',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          hintText: 'e.g. Aarav Patel',
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter your name';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Monthly Budget Target (₹) — optional',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _budgetController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'e.g. 50000',
                        ),
                        validator: (value) {
                          final trimmed = value?.trim() ?? '';
                          if (trimmed.isNotEmpty) {
                            final d = double.tryParse(trimmed);
                            if (d == null || d <= 0) {
                              return 'Enter a valid positive number';
                            }
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Primary Goal — optional',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        key: ValueKey(_selectedGoal ?? 'none'),
                        initialValue: _selectedGoal,
                        decoration: const InputDecoration(
                          hintText: 'Select a goal',
                        ),
                        items: _goalOptions
                            .map(
                              (g) => DropdownMenuItem(value: g, child: Text(g)),
                            )
                            .toList(),
                        onChanged: (value) => setState(() => _selectedGoal = value),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Currency',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        key: ValueKey(_selectedCurrency),
                        initialValue: _selectedCurrency,
                        isExpanded: true,
                        decoration: const InputDecoration(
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
                        onChanged: (value) {
                          if (value == 'INR') {
                            setState(() => _selectedCurrency = 'INR');
                          }
                        },
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Gender — optional',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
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
                            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 28),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _isSaving ? null : _skip,
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                              ),
                              child: const Text('Skip for now'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              onPressed: _isSaving ? null : _saveProfile,
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                backgroundColor: accent,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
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
                                  : const Text('Save & Continue'),
                            ),
                          ),
                        ],
                      ),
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
