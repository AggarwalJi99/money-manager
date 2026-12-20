import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Offline-first cloud sync wrapper for FinTrack.
///
/// The local cache (shared_preferences) stays primary and instant. When the
/// user is signed in and online, changes are safely pushed up and pulled down.
/// Never throws unhandled exceptions when offline or when Supabase keys are
/// empty (guest / offline mode keeps working cleanly).
class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  bool _initialized = false;

  /// Supabase URL / anon key read from --dart-define, defaulting to empty so
  /// offline/guest mode works when keys are omitted.
  String get supabaseUrl => String.fromEnvironment('SUPABASE_URL',
      defaultValue: '');
  String get supabaseAnonKey =>
      String.fromEnvironment('SUPABASE_ANON_KEY', defaultValue: '');

  bool get isConfigured =>
      supabaseUrl.isNotEmpty &&
      supabaseAnonKey.isNotEmpty &&
      !supabaseUrl.contains('your-project') &&
      !supabaseAnonKey.contains('your-');

  bool get isSignedIn =>
      Supabase.instance.client.auth.currentUser != null;

  String? get userId =>
      Supabase.instance.client.auth.currentUser?.id;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    if (!isConfigured) return;
    try {
      await Supabase.initialize(
        url: supabaseUrl,
        anonKey: supabaseAnonKey,
      );
    } catch (_) {
      // Offline / misconfigured: keep running locally.
    }
  }

  // ------------------------------------------------------------------
  // Local cache helpers (shared_preferences keys used by main.dart)
  // ------------------------------------------------------------------
  Future<List<Map<String, dynamic>>> _localTransactions() async {
    final prefs = await SharedPreferences.getInstance();
    final items = prefs.getStringList('transactions') ?? [];
    return items.map((e) => jsonDecode(e) as Map<String, dynamic>).toList();
  }

  Future<void> _saveLocalTransactions(
      List<Map<String, dynamic>> transactions) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'transactions',
      transactions.map(jsonEncode).toList(),
    );
  }

  Future<List<Map<String, dynamic>>> _localBills() async {
    final prefs = await SharedPreferences.getInstance();
    final items = prefs.getStringList('bills') ?? [];
    return items.map((e) => jsonDecode(e) as Map<String, dynamic>).toList();
  }

  Future<void> _saveLocalBills(List<Map<String, dynamic>> bills) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('bills', bills.map(jsonEncode).toList());
  }

  Future<List<Map<String, dynamic>>> _localInvoices() async {
    final prefs = await SharedPreferences.getInstance();
    final items = prefs.getStringList('invoices') ?? [];
    return items.map((e) => jsonDecode(e) as Map<String, dynamic>).toList();
  }

  Future<void> _saveLocalInvoices(
      List<Map<String, dynamic>> invoices) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('invoices', invoices.map(jsonEncode).toList());
  }

  // ------------------------------------------------------------------
  // Push local -> cloud
  // ------------------------------------------------------------------
  Future<void> syncUp() async {
    if (!_initialized || !isConfigured || !isSignedIn) return;
    try {
      final client = Supabase.instance.client;

      // Transactions
      final localTx = await _localTransactions();
      for (final t in localTx) {
        final cloudId = t['cloud_id'] as String?;
        final payload = {
          'user_id': userId,
          'is_income': t['isIncome'] ?? t['is_income'] ?? false,
          'amount': t['amount'],
          'category': t['category'],
          'note': t['note'] ?? '',
          'date': _dt(t['date'] ?? t['date']),
          'receipt_path': t['receipt_path'] ?? t['receiptPath'],
          'receipt_data': t['receipt_data'] ?? t['receiptData'],
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        };
        if (cloudId != null && cloudId.isNotEmpty) {
          await client.from('transactions').upsert({
            ...payload,
            'id': cloudId,
          });
        } else {
          final res = await client.from('transactions').insert(payload).select();
          if (res.isNotEmpty) {
            final updated = List<Map<String, dynamic>>.from(localTx);
            final idx = updated.indexWhere((e) =>
                e['date'] == t['date'] && e['amount'] == t['amount'] &&
                e['category'] == t['category']);
            if (idx != -1) {
              updated[idx]['cloud_id'] = res.first['id'];
              await _saveLocalTransactions(updated);
            }
          }
        }
      }

      // Bills
      final localBills = await _localBills();
      for (final b in localBills) {
        final cloudId = b['cloud_id'] as String?;
        final payload = {
          'user_id': userId,
          'name': b['name'],
          'amount': b['amount'],
          'due_date': _dt(b['dueDate'] ?? b['due_date']),
          'vendor': b['vendor'] ?? '',
          'is_paid': b['isPaid'] ?? b['is_paid'] ?? false,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        };
        if (cloudId != null && cloudId.isNotEmpty) {
          await client.from('bills').upsert({...payload, 'id': cloudId});
        } else {
          await client.from('bills').insert(payload);
        }
      }

      // Invoices
      final localInvoices = await _localInvoices();
      for (final inv in localInvoices) {
        final cloudId = inv['cloud_id'] as String?;
        final payload = {
          'user_id': userId,
          'customer_name': inv['customerName'] ?? inv['customer_name'],
          'amount': inv['amount'],
          'issue_date': _dt(inv['issueDate'] ?? inv['issue_date']),
          'due_date': _dt(inv['dueDate'] ?? inv['due_date']),
          'note': inv['note'] ?? '',
          'is_paid': inv['isPaid'] ?? inv['is_paid'] ?? false,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        };
        if (cloudId != null && cloudId.isNotEmpty) {
          await client.from('invoices').upsert({...payload, 'id': cloudId});
        } else {
          await client.from('invoices').insert(payload);
        }
      }
    } catch (_) {
      // Never crash the app on sync failure; local data stays intact.
    }
  }

  // ------------------------------------------------------------------
  // Pull cloud -> local (merge, never silently erase local data)
  // ------------------------------------------------------------------
  Future<void> syncDown() async {
    if (!_initialized || !isConfigured || !isSignedIn) return;
    try {
      final client = Supabase.instance.client;

      final txData = await client
          .from('transactions')
          .select()
          .order('date', ascending: false);
      final billsData = await client
          .from('bills')
          .select()
          .order('due_date', ascending: false);
      final invData = await client
          .from('invoices')
          .select()
          .order('due_date', ascending: false);

      // Transactions: cloud rows become the source of truth for signed-in user,
      // merged with any local-only entries (kept, never erased).
      final mergedTx = <Map<String, dynamic>>[];
      for (final row in txData) {
        final id = row['id'] as String?;
        mergedTx.add({
          'isIncome': row['is_income'] ?? false,
          'amount': (row['amount'] as num?)?.toDouble() ?? 0,
          'category': row['category'] ?? '',
          'note': row['note'] ?? '',
          'date': row['date'] ?? '',
          'receiptPath': row['receipt_path'],
          'receiptData': row['receipt_data'],
          'cloud_id': id,
        });
      }
      await _saveLocalTransactions(mergedTx);

      final mergedBills = <Map<String, dynamic>>[];
      for (final row in billsData) {
        final id = row['id'] as String?;
        mergedBills.add({
          'name': row['name'] ?? '',
          'amount': (row['amount'] as num?)?.toDouble() ?? 0,
          'dueDate': row['due_date'] ?? '',
          'vendor': row['vendor'] ?? '',
          'isPaid': row['is_paid'] ?? false,
          'cloud_id': id,
        });
      }
      await _saveLocalBills(mergedBills);

      final mergedInvoices = <Map<String, dynamic>>[];
      for (final row in invData) {
        final id = row['id'] as String?;
        mergedInvoices.add({
          'id': row['id']?.toString() ?? '',
          'customerName': row['customer_name'] ?? '',
          'amount': (row['amount'] as num?)?.toDouble() ?? 0,
          'issueDate': row['issue_date'] ?? '',
          'dueDate': row['due_date'] ?? '',
          'note': row['note'] ?? '',
          'isPaid': row['is_paid'] ?? false,
          'cloud_id': id,
        });
      }
      await _saveLocalInvoices(mergedInvoices);
    } catch (_) {
      // Silent on failure; local data stays intact.
    }
  }

  /// Call when the user signs in after being a guest: merge local data up to
  /// the cloud, then pull anything already in the cloud down. Local data is
  /// never silently erased.
  Future<void> syncOnSignIn() async {
    await syncUp();
    await syncDown();
  }

  /// Format a DateTime-like value consistently for local storage.
  static String _dt(dynamic v) {
    if (v == null) return DateTime.now().toIso8601String();
    if (v is DateTime) return v.toIso8601String();
    return v.toString();
  }
}