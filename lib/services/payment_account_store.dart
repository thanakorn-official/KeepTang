import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/payment_account.dart';
import '../models/transaction_model.dart';
import '../utils/money.dart';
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
    // Accounts come first in their own order (that is the order the
    // dashboard lists them); names that only exist in the old list follow.
    final ordered = <String>[for (final a in after) a.name];
    final beforeNames = [for (final a in before) a.name];
    // Nothing changed about the accounts themselves: leave the order the
    // user gave the list (it may mix accounts and old names).
    final untouched = beforeNames.length == ordered.length &&
        [for (var i = 0; i < ordered.length; i++) beforeNames[i] == ordered[i]]
            .every((same) => same);
    if (untouched && raw != null) {
      names.add(reservedName);
      await prefs.setString(key, jsonEncode(names));
      return;
    }
    names = [...ordered, ...names.where((n) => !ordered.contains(n))];
    names.add(reservedName);
    await prefs.setString(key, jsonEncode(names));
  }

  /// The order the main page lists payment names in (accounts and old names
  /// together). "Unspecified" always stays last.
  static Future<void> saveNameOrder(List<String> names) async {
    final prefs = await SharedPreferences.getInstance();
    final cleaned = [
      for (final n in names)
        if (n != reservedName) n,
      reservedName,
    ];
    await prefs.setString(GuestService.workspacePreferenceKey(_paymentsListKey),
        jsonEncode(cleaned));
    await GuestService.saveCustomSettings();
  }

  static const _iconsKey = 'app_payment_icon_codes';
  static const _colorsKey = 'app_payment_color_values';

  /// Names of the older payment list that have no account behind them.
  static Future<List<String>> loadLegacyOnlyNames() async {
    final prefs = await SharedPreferences.getInstance();
    final raw =
        prefs.getString(GuestService.workspacePreferenceKey(_paymentsListKey));
    if (raw == null) return [];
    try {
      final accounts = (await load(prefs)).map((a) => a.name).toSet();
      return [
        for (final n in (jsonDecode(raw) as List).map((e) => '$e'))
          if (n != reservedName && !accounts.contains(n)) n,
      ];
    } catch (_) {
      return [];
    }
  }

  /// Net balance (satang) of the transactions recorded under each of
  /// [names]: income adds, expense subtracts (a transfer leg counts like any
  /// other leg). A name with no transaction is 0. Deleted (in the trash) and
  /// hidden entries are left out, exactly as the dashboard's own balance
  /// leaves them out, so the two always agree.
  static Map<String, int> balancesFromTransactions(
      Iterable<Map<String, dynamic>> docs, Set<String> names) {
    final totals = {for (final n in names) n: 0};
    for (final d in docs) {
      if (TransactionModel.inTrash(d) || d['hiddenFromDashboard'] == true) {
        continue;
      }
      final name = d['paymentMethod']?.toString();
      final amount = d['amount'];
      if (name == null || !totals.containsKey(name) || amount is! num) {
        continue;
      }
      final satang = Money.fromBaht(amount);
      final expense = d['isExpense'] == 1 || d['isExpense'] == true;
      totals[name] = totals[name]! + (expense ? -satang : satang);
    }
    return totals;
  }

  /// Reads the transactions once and returns [balancesFromTransactions].
  /// Empty when they cannot be read (offline, timeout); the caller then
  /// starts the account at 0 rather than guessing.
  static Future<Map<String, int>> loadLegacyBalances(Set<String> names) async {
    if (names.isEmpty) return {};
    try {
      final snap = await GuestService.activeDocument
          .collection('transactions')
          .get()
          .timeout(const Duration(seconds: 20));
      return balancesFromTransactions(snap.docs.map((d) => d.data()), names);
    } catch (_) {
      return {};
    }
  }

  static Future<Map<String, int>> _loadIntMap(
      SharedPreferences prefs, String key) async {
    final raw = prefs.getString(GuestService.workspacePreferenceKey(key));
    if (raw == null) return {};
    try {
      return {
        for (final e in (jsonDecode(raw) as Map).entries)
          if (e.value is int) '${e.key}': e.value as int,
      };
    } catch (_) {
      return {};
    }
  }

  /// Custom icon code and colour per account name (what the dashboard uses).
  static Future<({Map<String, int> icons, Map<String, int> colors})>
      loadStyles() async {
    final prefs = await SharedPreferences.getInstance();
    return (
      icons: await _loadIntMap(prefs, _iconsKey),
      colors: await _loadIntMap(prefs, _colorsKey),
    );
  }

  /// Saves (or, with nulls, clears) the custom icon and colour of [name].
  static Future<void> saveStyle(
    String name, {
    int? iconCode,
    int? colorValue,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    for (final entry in {_iconsKey: iconCode, _colorsKey: colorValue}.entries) {
      final map = await _loadIntMap(prefs, entry.key);
      if (entry.value == null) {
        map.remove(name);
      } else {
        map[name] = entry.value!;
      }
      await prefs.setString(
          GuestService.workspacePreferenceKey(entry.key), jsonEncode(map));
    }
    await GuestService.saveCustomSettings();
  }
}
