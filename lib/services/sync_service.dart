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
/// - Does NOT call `Supabase.initialize()` (owned solely by AuthService).
/// - Uses user-scoped SharedPreferences keys so accounts never leak data:
///     `transactions_<userId>`, `bills_<userId>`, `invoices_<userId>`,
///     `custom_expense_categories_<userId>`, `pending_sync_<userId>`
/// - Queues offline mutations persistently and flushes BEFORE pulling server data.
/// - Preserves `client_id` on upsert (`onConflict: 'client_id'`) for zero duplicates.
/// - Isolates each table during sync and adds timeouts so one slow/failing table
///   cannot stall the UI or hide the real Supabase error.
/// - Self-heals `_userId` from active Supabase session if ever unbound.
/// - On Sign Out, clears the outgoing user's local cache and pending queue.
class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  static const Duration _requestTimeout = Duration(seconds: 12);

  bool _supabaseReady = false;
  bool _isFlushing = false;
  bool _isSyncInFlight = false;
  String? _userId;

  final List<Map<String, dynamic>> _pendingQueue = [];

  final ValueNotifier<bool> isSyncing = ValueNotifier<bool>(false);
  final ValueNotifier<int> pendingCount = ValueNotifier<int>(0);
  final ValueNotifier<DateTime?> lastSyncedAt = ValueNotifier<DateTime?>(null);
  final ValueNotifier<String?> lastError = ValueNotifier<String?>(null);
  final ValueNotifier<bool> lastErrorIsOffline = ValueNotifier<bool>(false);

  /// Incremented after every pull that updated at least one table.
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

  /// Ensures `_userId` is bound whenever Supabase holds a live session.
  Future<String?> _ensureBoundUserId() async {
    if (_userId != null && _userId!.isNotEmpty) return _userId;
    if (!isConfigured) return null;

    final authUid = Supabase.instance.client.auth.currentUser?.id;
    if (authUid == null || authUid.isEmpty) return null;

    _userId = authUid;
    await _loadPendingQueue(authUid);
    await _loadLastSynced(authUid);
    return authUid;
  }

  bool _looksOffline(Object error) {
    if (error is TimeoutException) return true;
    final lower = error.toString().toLowerCase();
    return lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('network is unreachable') ||
        lower.contains('connection refused') ||
        lower.contains('connection reset') ||
        lower.contains('connection closed') ||
        lower.contains('software caused connection abort');
  }

  String _formatError(String scope, Object error) {
    if (error is PostgrestException) {
      final code = error.code != null && error.code!.isNotEmpty
          ? ' (${error.code})'
          : '';
      return '$scope$code: ${error.message}';
    }
    if (error is TimeoutException) {
      return '$scope: request timed out (${_requestTimeout.inSeconds}s).';
    }
    if (_looksOffline(error)) {
      return '$scope: no internet connection.';
    }
    final text = error.toString();
    final trimmed = text.length > 140 ? '${text.substring(0, 140)}…' : text;
    return '$scope: $trimmed';
  }

  /// Called when a user signs in or restores an active session.
  Future<void> onUserSignedIn(String userId) async {
    if (userId.isEmpty) return;
    final switchingUser = _userId != null && _userId != userId;
    if (switchingUser) {
      _pendingQueue.clear();
      pendingCount.value = 0;
    }
    final alreadyBound = _userId == userId;
    // Set synchronously before any await so AuthService & UI see it immediately.
    _userId = userId;
    if (!alreadyBound) {
      await _loadPendingQueue(userId);
      await _loadLastSynced(userId);
    }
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
    lastErrorIsOffline.value = false;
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

  /// Queue and attempt to push an upsert to Supabase (`transactions`, `bills`, or `invoices`).
  Future<void> upsertRecord({
    required String table,
    required String clientId,
    required Map<String, dynamic> payload,
  }) async {
    final userId = await _ensureBoundUserId();
    if (userId == null || userId.isEmpty) return;

    final normalized = Map<String, dynamic>.from(payload)
      ..['user_id'] = userId
      ..['client_id'] = clientId;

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

  /// Queue and attempt to push a delete to Supabase (`transactions`, `bills`, or `invoices`).
  Future<void> deleteRecord({
    required String table,
    required String clientId,
  }) async {
    final userId = await _ensureBoundUserId();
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
    final userId = await _ensureBoundUserId();
    if (userId == null || !isConfigured) {
      lastErrorIsOffline.value = !isConfigured;
      lastError.value = isConfigured
          ? 'Not signed in.'
          : 'Cloud sync unavailable in local mode.';
      return false;
    }
    if (_isSyncInFlight) return false;

    _isSyncInFlight = true;
    isSyncing.value = true;
    lastError.value = null;
    lastErrorIsOffline.value = false;

    final errors = <String>[];
    var allOffline = true;
    var anyPullSucceeded = false;

    void recordError(String scope, Object e) {
      if (!_looksOffline(e)) allOffline = false;
      final formatted = _formatError(scope, e);
      errors.add(formatted);
      debugPrint('SyncService error — $formatted');
    }

    try {
      final flushError = await _flushQueue(userId);
      if (_userId != userId) return false;
      if (flushError != null) {
        if (!flushError.$2) allOffline = false;
        errors.add(flushError.$1);
      }

      try {
        await _pullTransactions(userId);
        anyPullSucceeded = true;
      } catch (e) {
        recordError('transactions', e);
      }
      if (_userId != userId) return false;

      try {
        await _pullBills(userId);
        anyPullSucceeded = true;
      } catch (e) {
        recordError('bills', e);
      }
      if (_userId != userId) return false;

      try {
        await _pullInvoices(userId);
        anyPullSucceeded = true;
      } catch (e) {
        recordError('invoices', e);
      }
      if (_userId != userId) return false;

      if (anyPullSucceeded) {
        dataVersion.value++;
      }

      if (errors.isEmpty) {
        await _saveLastSynced(userId, DateTime.now());
        lastError.value = null;
        lastErrorIsOffline.value = false;
        return true;
      }

      lastErrorIsOffline.value = allOffline;
      lastError.value = errors.join('\n');
      return false;
    } finally {
      _isSyncInFlight = false;
      if (_userId == userId || _userId == null) {
        isSyncing.value = false;
      }
    }
  }

  Future<(String, bool)?> _flushQueue(String userId) async {
    if (_isFlushing || _pendingQueue.isEmpty || !isConfigured) return null;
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
          await client
              .from(table)
              .upsert(payload, onConflict: 'client_id')
              .timeout(_requestTimeout);
        } else if (op == 'delete') {
          await client
              .from(table)
              .delete()
              .eq('user_id', userId)
              .eq('client_id', clientId)
              .timeout(_requestTimeout);
        }

        if (_userId != userId) break;
        _pendingQueue.removeAt(0);
        await _savePendingQueue(userId);
      }
      return null;
    } catch (e) {
      final isOffline = _looksOffline(e);
      final failedTable = _pendingQueue.isNotEmpty
          ? (_pendingQueue.first['table']?.toString() ?? 'upload')
          : 'upload';
      final msg = _formatError('push $failedTable', e);
      lastErrorIsOffline.value = isOffline;
      lastError.value = msg;
      debugPrint('SyncService._flushQueue error: $msg');
      return (msg, isOffline);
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
        .order('date', ascending: false)
        .timeout(_requestTimeout);

    final pendingIds = _pendingIdsFor('transactions', userId);
    final prefs = await SharedPreferences.getInstance();
    final key = scopedKey('transactions', userId);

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
        .order('due_date', ascending: false)
        .timeout(_requestTimeout);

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
        .order('due_date', ascending: false)
        .timeout(_requestTimeout);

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
        'issueDate':
            m['issue_date']?.toString() ?? DateTime.now().toIso8601String(),
        'dueDate': m['due_date']?.toString() ?? DateTime.now().toIso8601String(),
        'note': m['note']?.toString() ?? '',
        'isPaid': m['is_paid'] == true,
      };
    }

    for (final localItem in preserved) {
      final cid =
          (localItem['clientId'] as String?) ?? (localItem['id'] as String?);
      if (cid != null && cid.isNotEmpty) merged[cid] = localItem;
    }

    await prefs.setStringList(key, merged.values.map(jsonEncode).toList());
  }
}
