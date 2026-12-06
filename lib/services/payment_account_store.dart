import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/payment_account.dart';
import 'guest_service.dart';

/// Persists typed payment accounts and the append-only balance ledger in the
/// workspace's preferences (which `GuestService` syncs to the cloud), and
/// mirrors account names into the legacy `app_payments_list` so the existing
/// dashboard keeps working unchanged.
class PaymentAccountStore {
  PaymentAccountStore._();

  static const accountsKey = 'app_payment_accounts_v2';
  static const ledgerKey = 'app_balance_ledger_v2';
  static const _paymentsListKey = 'app_payments_list';
  static const reservedName = 'ไม่ระบุ';
  static final _random = Random.secure();

  static String newId(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${_random.nextInt(1 << 20).toRadixString(36)}';

  static Future<List<PaymentAccount>> load([SharedPreferences? p]) async {
    final prefs = p ?? await SharedPreferences.getInstance();
    final raw =
        prefs.getString(GuestService.workspacePreferenceKey(accountsKey));
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map(PaymentAccount.tryFromJson)
          .whereType<PaymentAccount>()
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<List<BalanceAdjustment>> loadLedger(
      [SharedPreferences? p]) async {
    final prefs = p ?? await SharedPreferences.getInstance();
    final raw = prefs.getString(GuestService.workspacePreferenceKey(ledgerKey));
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map(BalanceAdjustment.tryFromJson)
          .whereType<BalanceAdjustment>()
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Replaces the account list and records opening-balance entries for new
  /// accounts. Existing ledger entries are preserved untouched.
  static Future<void> saveAccounts(
    List<PaymentAccount> accounts, {
    DateTime? now,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final previous = await load(prefs);
    final ledger = await loadLedger(prefs);
    final known = previous.map((a) => a.id).toSet();
    final at = now ?? DateTime.now();
    for (final account in accounts.where((a) => !known.contains(a.id))) {
      ledger.add(BalanceAdjustment(
        id: newId('adj'),
        accountId: account.id,
        kind: BalanceAdjustmentKind.opening,
        previousBalanceSatang: 0,
        newBalanceSatang: account.referenceBalanceSatang,
        effectiveAt: account.referenceAt,
        createdAt: at,
        reason: '',
      ));
    }
    await prefs.setString(GuestService.workspacePreferenceKey(accountsKey),
        jsonEncode(accounts.map((a) => a.toJson()).toList()));
    await prefs.setString(GuestService.workspacePreferenceKey(ledgerKey),
        jsonEncode(ledger.map((e) => e.toJson()).toList()));
    await _syncNames(prefs, previous, accounts);
    await GuestService.saveCustomSettings();
  }

  /// Sets a new reference balance and appends an audit entry. The previous
  /// value is kept in the ledger forever.
  static Future<PaymentAccount> adjustBalance({
    required PaymentAccount account,
    required int newBalanceSatang,
    required String reason,
    required DateTime effectiveAt,
    DateTime? now,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final accounts = await load(prefs);
    final ledger = await loadLedger(prefs);
    final updated = account.copyWith(
      referenceBalanceSatang: newBalanceSatang,
      referenceAt: effectiveAt,
    );
    ledger.add(BalanceAdjustment(
      id: newId('adj'),
      accountId: account.id,
      kind: BalanceAdjustmentKind.manual,
      previousBalanceSatang: account.referenceBalanceSatang,
      newBalanceSatang: newBalanceSatang,
      effectiveAt: effectiveAt,
      createdAt: now ?? DateTime.now(),
      reason: reason.trim(),
    ));
    final next = [
      for (final a in accounts) a.id == account.id ? updated : a,
    ];
    await prefs.setString(GuestService.workspacePreferenceKey(accountsKey),
        jsonEncode(next.map((a) => a.toJson()).toList()));
    await prefs.setString(GuestService.workspacePreferenceKey(ledgerKey),
        jsonEncode(ledger.map((e) => e.toJson()).toList()));
    await GuestService.saveCustomSettings();
    return updated;
  }

  static Future<void> _syncNames(
    SharedPreferences prefs,
    List<PaymentAccount> before,
    List<PaymentAccount> after,
  ) async {
    final key = GuestService.workspacePreferenceKey(_paymentsListKey);
    List<String> names = [];
    final raw = prefs.getString(key);
    if (raw != null) {
      try {
        names = (jsonDecode(raw) as List).map((e) => '$e').toList();
      } catch (_) {}
    }
    final removed = before.map((a) => a.name).toSet()
      ..removeAll(after.map((a) => a.name));
    names.removeWhere(removed.contains);
    names.removeWhere((n) => n == reservedName);
    for (final a in after) {
      if (!names.contains(a.name)) names.add(a.name);
    }
    names.add(reservedName);
    await prefs.setString(key, jsonEncode(names));
  }
}
