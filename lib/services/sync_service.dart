import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/auth_config.dart';

/// Generates an RFC-4122 version 4 UUID using pure Dart (no extra package).
String generateUuidV4() {
  final rng = Random.secure();
  final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int b) => b.toRadixString(16).padLeft(2, '0');
  return '${hex(bytes[0])}${hex(bytes[1])}${hex(bytes[2])}${hex(bytes[3])}-'
      '${hex(bytes[4])}${hex(bytes[5])}-'
      '${hex(bytes[6])}${hex(bytes[7])}-'
      '${hex(bytes[8])}${hex(bytes[9])}-'
      '${hex(bytes[10])}${hex(bytes[11])}${hex(bytes[12])}'
      '${hex(bytes[13])}${hex(bytes[14])}${hex(bytes[15])}';
}

/// Offline-first bi-directional cloud sync service for FinTrack.
///
/// Key guarantees:
/// - Does NOT call Supabase.initialize() (owned solely by AuthService).
/// - Uses user-scoped SharedPreferences keys so accounts never leak data:
///     transactions_<userId>, bills_<userId>, invoices_<userId>,
///     custom_expense_categories_<userId>, pending_sync_<userId>
/// - Queues offline mutations persistently and flushes BEFORE pulling server data.
/// - Preserves client_id on upsert (onConflict: 'client_id') for zero duplicates.
/// - Deletes both remotely and locally scoped to auth.uid() + client_id.
/// - On Sign Out, clears the outgoing user's local cache and pending queue.
class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  bool _supabaseReady = false;
  bool _isFlushing = false;
  bool _isSyncInFlight = false;
  String? _userId;

  final List<Map<String, dynamic>> _pendingQueue = [];

  final ValueNotifier<bool> isSyncing = ValueNotifier<bool>(false);
  final ValueNotifier<int> pendingCount = ValueNotifier<int>(0);
  final ValueNotifier<DateTime?> lastSyncedAt = ValueNotifier<DateTime?>(null);
  final ValueNotifier<String?> lastError = ValueNotifier<String?>(null);

  /// Incremented after every successful pull so HomeScreen reloads scoped data.
  final ValueNotifier<int> dataVersion = ValueNotifier<int>(0);

  void markSupabaseReady(bool ready) {
    _supabaseReady = ready;
  }

  bool get isConfigured => AuthConfig.isConfigured && _supabaseReady;
  String? get currentUserId => _userId;

  static String scopedKey(String base, String? userId) {
    if (userId == null || userId.isEmpty) return base;
    return '${base}_$userId';
  }

  /// Called when a user signs in or restores an active session.
  Future<void> onUserSignedIn(String userId) async {
    if (userId.isEmpty) return;
    final switchingUser = _userId != null && _userId != userId;
    if (switchingUser) {
      _pendingQueue.clear();
      pendingCount.value = 0;
    }
    _userId = userId;
    await _loadPendingQueue(userId);
    await _loadLastSynced(userId);
    if (isConfigured) {
      await syncNow();
    }
  }

  /// Called on Sign Out to wipe outgoing user's local caches & in-memory queue.
  Future<void> clearSignedInUser([String? explicitUserId]) async {
    final outgoingUserId = explicitUserId ?? _userId;
    _userId = null;
    _pendingQueue.clear();
    pendingCount.value = 0;
    lastSyncedAt.value = null;
    lastError.value = null;
    isSyncing.value = false;

    if (outgoingUserId != null && outgoingUserId.isNotEmpty) {
      await _wipeOutgoingUserData(outgoingUserId);
    }
  }

  Future<void> _wipeOutgoingUserData(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(scopedKey('transactions', userId));
    await prefs.remove(scopedKey('bills', userId));
    await prefs.remove(scopedKey('invoices', userId));
    await prefs.remove(scopedKey('custom_expense_categories', userId));
    await prefs.remove(scopedKey('pending_sync', userId));
    await prefs.remove(scopedKey('last_synced_at', userId));
    // Also clean any legacy un-scoped invoice cache written by older builds.
    await prefs.remove('local_invoices');
  }

  Future<void> _loadPendingQueue(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(scopedKey('pending_sync', userId));
    _pendingQueue.clear();
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        for (final entry in decoded) {
          if (entry is Map) {
            _pendingQueue.add(Map<String, dynamic>.from(entry));
          }
        }
      } catch (_) {
        _pendingQueue.clear();
      }
    }
    pendingCount.value = _pendingQueue.length;
  }

  Future<void> _savePendingQueue(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      scopedKey('pending_sync', userId),
      jsonEncode(_pendingQueue),
    );
    pendingCount.value = _pendingQueue.length;
  }

  Future<void> _loadLastSynced(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(scopedKey('last_synced_at', userId));
    lastSyncedAt.value = raw != null ? DateTime.tryParse(raw) : null;
  }

  Future<void> _saveLastSynced(String userId, DateTime time) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      scopedKey('last_synced_at', userId),
      time.toIso8601String(),
    );
    if (_userId == userId) {
      lastSyncedAt.value = time;
    }
  }

  /// Queue and attempt to push an upsert to Supabase ('transactions', 'bills', or 'invoices').
  Future<void> upsertRecord({
    required String table,
    required String clientId,
    required Map<String, dynamic> payload,
  }) async {
    final userId = _userId;
    if (userId == null || userId.isEmpty) return;

    final normalized = Map<String, dynamic>.from(payload)
      ..['user_id'] = userId
      ..['client_id'] = clientId;

    // Replace any older queued mutation for the same table + client_id.
    _pendingQueue.removeWhere(
      (item) => item['table'] == table && item['client_id'] == clientId,
    );
    _pendingQueue.add({
      'table': table,
      'operation': 'upsert',
      'client_id': clientId,
      'user_id': userId,
      'payload': normalized,
    });
    await _savePendingQueue(userId);

    if (isConfigured) {
      await _flushQueue(userId);
    }
  }

  /// Queue and attempt to push a delete to Supabase ('transactions', 'bills', or 'invoices').
  Future<void> deleteRecord({
    required String table,
    required String clientId,
  }) async {
    final userId = _userId;
    if (userId == null || userId.isEmpty) return;

    _pendingQueue.removeWhere(
      (item) => item['table'] == table && item['client_id'] == clientId,
    );
    _pendingQueue.add({
      'table': table,
      'operation': 'delete',
      'client_id': clientId,
      'user_id': userId,
    });
    await _savePendingQueue(userId);

    if (isConfigured) {
      await _flushQueue(userId);
    }
  }

  /// Full manual or automatic sync: flush pending writes first, then pull all tables.
  Future<bool> syncNow() async {
    final userId = _userId;
    if (userId == null || !isConfigured) {
      lastError.value = isConfigured ? 'Not signed in.' : 'Cloud sync unavailable offline.';
      return false;
    }
    if (_isSyncInFlight) return false;

    _isSyncInFlight = true;
    isSyncing.value = true;
    lastError.value = null;

    try {
      await _flushQueue(userId);
      if (_userId != userId) return false;

      await _pullTransactions(userId);
      if (_userId != userId) return false;

      await _pullBills(userId);
      if (_userId != userId) return false;

      await _pullInvoices(userId);
      if (_userId != userId) return false;

      await _saveLastSynced(userId, DateTime.now());
      dataVersion.value++;
      return true;
    } catch (e) {
      if (_userId == userId) {
        lastError.value = 'Sync paused — changes stay saved locally.';
      }
      debugPrint('SyncService.syncNow error: $e');
      return false;
    } finally {
      _isSyncInFlight = false;
      if (_userId == userId || _userId == null) {
        isSyncing.value = false;
      }
    }
  }

  Future<void> _flushQueue(String userId) async {
    if (_isFlushing || _pendingQueue.isEmpty || !isConfigured) return;
    _isFlushing = true;
    try {
      final client = Supabase.instance.client;
      while (_pendingQueue.isNotEmpty && _userId == userId) {
        final item = _pendingQueue.first;
        if (item['user_id'] != userId) {
          _pendingQueue.removeAt(0);
          continue;
        }
        final table = item['table'] as String? ?? '';
        final op = item['operation'] as String? ?? '';
        final clientId = item['client_id'] as String? ?? '';
        if (table.isEmpty || clientId.isEmpty) {
          _pendingQueue.removeAt(0);
          await _savePendingQueue(userId);
          continue;
        }

        if (op == 'upsert') {
          final payload = Map<String, dynamic>.from(
            (item['payload'] as Map?) ?? const {},
          );
          payload['user_id'] = userId;
          payload['client_id'] = clientId;
          await client.from(table).upsert(payload, onConflict: 'client_id');
        } else if (op == 'delete') {
          await client
              .from(table)
              .delete()
              .eq('user_id', userId)
              .eq('client_id', clientId);
        }

        if (_userId != userId) break;
        _pendingQueue.removeAt(0);
        await _savePendingQueue(userId);
      }
    } catch (e) {
      lastError.value = 'Offline — ${_pendingQueue.length} change(s) pending.';
      debugPrint('SyncService._flushQueue error: $e');
    } finally {
      _isFlushing = false;
    }
  }

  Set<String> _pendingIdsFor(String table, String userId) {
    return _pendingQueue
        .where((i) => i['table'] == table && i['user_id'] == userId)
        .map((i) => i['client_id'] as String? ?? '')
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  Future<void> _pullTransactions(String userId) async {
    final rows = await Supabase.instance.client
        .from('transactions')
        .select()
        .eq('user_id', userId)
        .order('date', ascending: false);

    final pendingIds = _pendingIdsFor('transactions', userId);
    final prefs = await SharedPreferences.getInstance();
    final key = scopedKey('transactions', userId);

    // Preserve any local rows that still have unsynced pending mutations.
    final preserved = <Map<String, dynamic>>[];
    if (pendingIds.isNotEmpty) {
      final existing = prefs.getStringList(key) ?? const [];
      for (final raw in existing) {
        try {
          final m = jsonDecode(raw) as Map<String, dynamic>;
          final cid = m['clientId'] as String? ?? '';
          if (pendingIds.contains(cid)) preserved.add(m);
        } catch (_) {}
      }
    }

    final merged = <String, Map<String, dynamic>>{};
    for (final row in (rows as List)) {
      final m = Map<String, dynamic>.from(row as Map);
      final cid = (m['client_id'] as String?)?.isNotEmpty == true
          ? m['client_id'] as String
          : generateUuidV4();
      if (pendingIds.contains(cid)) continue;
      merged[cid] = {
        'clientId': cid,
        'isIncome': m['is_income'] == true,
        'amount': (m['amount'] as num?)?.toDouble() ?? 0.0,
        'category': m['category']?.toString() ?? 'Other',
        'note': m['note']?.toString() ?? '',
        'date': m['date']?.toString() ?? DateTime.now().toIso8601String(),
        'receiptPath': m['receipt_path'] as String?,
        'receiptData': m['receipt_data'] as String?,
      };
    }

    for (final localItem in preserved) {
      final cid = localItem['clientId'] as String?;
      if (cid != null && cid.isNotEmpty) merged[cid] = localItem;
    }

    final list = merged.values.toList()
      ..sort((a, b) => (b['date'] as String).compareTo(a['date'] as String));
    await prefs.setStringList(key, list.map(jsonEncode).toList());
  }

  Future<void> _pullBills(String userId) async {
    final rows = await Supabase.instance.client
        .from('bills')
        .select()
        .eq('user_id', userId)
        .order('due_date', ascending: false);

    final pendingIds = _pendingIdsFor('bills', userId);
    final prefs = await SharedPreferences.getInstance();
    final key = scopedKey('bills', userId);

    final preserved = <Map<String, dynamic>>[];
    if (pendingIds.isNotEmpty) {
      final existing = prefs.getStringList(key) ?? const [];
      for (final raw in existing) {
        try {
          final m = jsonDecode(raw) as Map<String, dynamic>;
          final cid = m['clientId'] as String? ?? '';
          if (pendingIds.contains(cid)) preserved.add(m);
        } catch (_) {}
      }
    }

    final merged = <String, Map<String, dynamic>>{};
    for (final row in (rows as List)) {
      final m = Map<String, dynamic>.from(row as Map);
      final cid = (m['client_id'] as String?)?.isNotEmpty == true
          ? m['client_id'] as String
          : generateUuidV4();
      if (pendingIds.contains(cid)) continue;
      merged[cid] = {
        'clientId': cid,
        'name': m['name']?.toString() ?? '',
        'amount': (m['amount'] as num?)?.toDouble() ?? 0.0,
        'dueDate': m['due_date']?.toString() ?? DateTime.now().toIso8601String(),
        'vendor': m['vendor']?.toString() ?? '',
        'isPaid': m['is_paid'] == true,
      };
    }

    for (final localItem in preserved) {
      final cid = localItem['clientId'] as String?;
      if (cid != null && cid.isNotEmpty) merged[cid] = localItem;
    }

    await prefs.setStringList(key, merged.values.map(jsonEncode).toList());
  }

  Future<void> _pullInvoices(String userId) async {
    final rows = await Supabase.instance.client
        .from('invoices')
        .select()
        .eq('user_id', userId)
        .order('due_date', ascending: false);

    final pendingIds = _pendingIdsFor('invoices', userId);
    final prefs = await SharedPreferences.getInstance();
    final key = scopedKey('invoices', userId);

    final preserved = <Map<String, dynamic>>[];
    if (pendingIds.isNotEmpty) {
      final existing = prefs.getStringList(key) ?? const [];
      for (final raw in existing) {
        try {
          final m = jsonDecode(raw) as Map<String, dynamic>;
          final cid = m['clientId'] as String? ?? m['id'] as String? ?? '';
          if (pendingIds.contains(cid)) preserved.add(m);
        } catch (_) {}
      }
    }

    final merged = <String, Map<String, dynamic>>{};
    for (final row in (rows as List)) {
      final m = Map<String, dynamic>.from(row as Map);
      final cid = (m['client_id'] as String?)?.isNotEmpty == true
          ? m['client_id'] as String
          : (m['id']?.toString() ?? generateUuidV4());
      if (pendingIds.contains(cid)) continue;
      merged[cid] = {
        'id': m['id']?.toString() ?? cid,
        'clientId': cid,
        'customerName': m['customer_name']?.toString() ?? '',
        'amount': (m['amount'] as num?)?.toDouble() ?? 0.0,
        'issueDate': m['issue_date']?.toString() ?? DateTime.now().toIso8601String(),
        'dueDate': m['due_date']?.toString() ?? DateTime.now().toIso8601String(),
        'note': m['note']?.toString() ?? '',
        'isPaid': m['is_paid'] == true,
      };
    }

    for (final localItem in preserved) {
      final cid = (localItem['clientId'] as String?) ?? (localItem['id'] as String?);
      if (cid != null && cid.isNotEmpty) merged[cid] = localItem;
    }

    await prefs.setStringList(key, merged.values.map(jsonEncode).toList());
  }
}
