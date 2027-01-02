import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/payment_account.dart';
import '../models/transaction_model.dart';
import '../utils/l10n.dart';
import '../utils/money.dart';
import 'guest_service.dart';
import 'payment_account_store.dart';

/// One movement on an account, as the fill calculation sees it.
class FillEntry {
  const FillEntry({
    required this.signedSatang,
    required this.at,
    this.splitFrom,
    this.hidden = false,
  });

  /// Positive = money in, negative = money out.
  final int signedSatang;
  final DateTime at;

  /// Id of the entry this one was split off from, if any.
  final String? splitFrom;

  /// Hidden from the dashboard after the balance was typed. The fill still
  /// counts it, so hiding takes its money out of the balance instead of the
  /// fill making up for it. (An entry already hidden when the balance was
  /// typed is not an entry here at all: the typed balance left it out.)
  final bool hidden;
}

/// What the fill entry of an account should be.
class FillPlan {
  const FillPlan({
    required this.amountSatang,
    required this.isExpense,
    required this.at,
  });

  /// Always positive.
  final int amountSatang;
  final bool isExpense;
  final DateTime at;
}

/// Keeps the dashboard's balance of an account equal to the balance the
/// user typed for it.
///
/// The dashboard balance is the sum of an account's entries. When an
/// account is created with a balance (or slips are read for it later), the
/// entries rarely add up to that balance: income that never produced a slip
/// is missing. So each account gets one "fill" entry:
///
///   fill = typed balance - (slip/other income - expenses up to that moment)
///
/// e.g. balance 5,000, expense slips 20,000, income slips 1,000:
///   fill = 5,000 - (1,000 - 20,000) = 24,000 income.
///
/// The fill is dated just before the account's oldest entry, so the running
/// balance never dips below zero. The user can split it into real entries
/// (salary, gifts, ...); the split-off entries remember where they came
/// from, so a later recalculation counts them and shrinks the fill instead
/// of counting the money twice.
class BalanceFillService {
  BalanceFillService._();

  static String idFor(String accountId) => 'fill-$accountId';

  /// Whether an entry takes part in the fill of an account whose balance
  /// was typed at [referenceAt]: visible entries do, and so do entries
  /// hidden after that moment; entries hidden before it do not.
  static bool countsForFill(
          {required bool hidden,
          DateTime? hiddenAt,
          required DateTime referenceAt}) =>
      !hidden || (hiddenAt != null && hiddenAt.isAfter(referenceAt));

  /// Pure calculation; null when the entries already add up.
  @visibleForTesting
  static FillPlan? plan({
    required int referenceSatang,
    required DateTime referenceAt,
    required String fillId,
    required Iterable<FillEntry> entries,
  }) {
    var net = 0;
    DateTime? earliest;
    for (final e in entries) {
      final counts = e.splitFrom == fillId || !e.at.isAfter(referenceAt);
      if (!counts) continue;
      net += e.signedSatang;
      if (e.splitFrom != fillId &&
          (earliest == null || e.at.isBefore(earliest))) {
        earliest = e.at;
      }
    }
    final diff = referenceSatang - net;
    if (diff == 0) return null;
    final anchor = earliest == null || earliest.isAfter(referenceAt)
        ? referenceAt
        : earliest;
    return FillPlan(
      amountSatang: diff.abs(),
      isExpense: diff < 0,
      at: anchor.subtract(const Duration(minutes: 1)),
    );
  }

  /// Pure: the account's balance now = the typed balance plus whatever came
  /// in or went out after it was typed. Entries split off the fill are part
  /// of the typed balance already, so they never count twice.
  @visibleForTesting
  static int balanceNow({
    required int referenceSatang,
    required DateTime referenceAt,
    required String fillId,
    required Iterable<FillEntry> entries,
  }) {
    var later = 0;
    for (final e in entries) {
      if (e.splitFrom == fillId) continue;
      if (e.hidden) {
        // Hidden since the balance was typed: an older entry leaves the
        // balance now; a later one never joined it.
        if (!e.at.isAfter(referenceAt)) later -= e.signedSatang;
        continue;
      }
      if (!e.at.isAfter(referenceAt)) continue;
      later += e.signedSatang;
    }
    return referenceSatang + later;
  }

  /// Pure: the fill entries that no longer match [transactions] (everything
  /// stored, trash left out). A change with a null plan means "remove it".
  /// Nothing is listed for an account whose fill is already right.
  @visibleForTesting
  static List<({PaymentAccount account, FillPlan? plan})> staleFills(
    Iterable<PaymentAccount> accounts,
    List<TransactionModel> transactions,
  ) {
    final byId = {for (final t in transactions) t.id: t};
    final changes = <({PaymentAccount account, FillPlan? plan})>[];
    for (final account in accounts) {
      final fillId = idFor(account.id);
      final p = plan(
        referenceSatang: account.referenceBalanceSatang,
        referenceAt: account.referenceAt,
        fillId: fillId,
        entries: [
          for (final t in transactions)
            if (t.paymentMethod == account.name &&
                t.id != fillId &&
                countsForFill(
                    hidden: t.hiddenFromDashboard,
                    hiddenAt: t.hiddenAt,
                    referenceAt: account.referenceAt))
              FillEntry(
                signedSatang: t.isExpense
                    ? -Money.fromBaht(t.amount)
                    : Money.fromBaht(t.amount),
                at: t.date,
                splitFrom: t.splitFrom.isEmpty ? null : t.splitFrom,
                hidden: t.hiddenFromDashboard,
              ),
        ],
      );
      final existing = byId[fillId];
      if (p == null) {
        if (existing != null) changes.add((account: account, plan: null));
        continue;
      }
      final same = existing != null &&
          Money.fromBaht(existing.amount) == p.amountSatang &&
          existing.isExpense == p.isExpense &&
          existing.date == p.at &&
          existing.paymentMethod == account.name &&
          !existing.hiddenFromDashboard;
      if (!same) changes.add((account: account, plan: p));
    }
    return changes;
  }

  /// Puts right every fill entry that [transactions] (the main page's live
  /// list) shows to be out of date, e.g. after an entry dated before the
  /// typed balance was added, edited or deleted. Writes only what changed,
  /// so running it again on the result does nothing.
  static Future<int> reconcile(
    Iterable<PaymentAccount> accounts,
    List<TransactionModel> transactions,
  ) async {
    final changes = staleFills(accounts, transactions);
    for (final c in changes) {
      final ref = _col.doc(idFor(c.account.id));
      final p = c.plan;
      if (p == null) {
        await ref.delete();
      } else {
        await ref.set(_dataFor(c.account, p));
      }
    }
    return changes.length;
  }

  static Map<String, dynamic> _dataFor(PaymentAccount account, FillPlan p) => {
        'title':
            T.get(p.isExpense ? 'balanceFillExpense' : 'balanceFillIncome'),
        'amount': Money.toBaht(p.amountSatang),
        'date': p.at.toIso8601String(),
        'isExpense': p.isExpense ? 1 : 0,
        'category': PaymentAccountStore.reservedName,
        'paymentMethod': account.name,
        'balanceFillFor': account.id,
        ...{'referenceNumber': '', 'transactionNo': ''},
      };

  static CollectionReference<Map<String, dynamic>> get _col =>
      GuestService.activeDocument.collection('transactions');

  /// Recalculates and writes (or removes) the fill entry of [account].
  /// Returns the plan that was applied (null = no fill needed).
  static Future<FillPlan?> sync(PaymentAccount account) async =>
      (await _syncDetailed(account)).plan;

  /// Brings every account's fill entry up to date and returns each one's
  /// balance now (by account id), the same figure the main page shows. An
  /// account that cannot be read keeps its typed balance.
  static Future<Map<String, int>> balancesNow(
      Iterable<PaymentAccount> accounts) async {
    final out = <String, int>{};
    for (final a in accounts) {
      try {
        out[a.id] = (await _syncDetailed(a)).now;
      } catch (error) {
        debugPrint('Could not balance account ${a.name}: $error');
        out[a.id] = a.referenceBalanceSatang;
      }
    }
    return out;
  }

  static Future<({FillPlan? plan, int now})> _syncDetailed(
      PaymentAccount account) async {
    final fillId = idFor(account.id);
    final snap = await _col
        .where('paymentMethod', isEqualTo: account.name)
        .get()
        .timeout(const Duration(seconds: 20));
    final entries = <FillEntry>[];
    Map<String, dynamic>? existing;
    for (final doc in snap.docs) {
      final d = doc.data();
      if (doc.id == fillId) {
        existing = d;
        continue;
      }
      if (TransactionModel.inTrash(d)) continue;
      final hidden = d['hiddenFromDashboard'] == true;
      if (!countsForFill(
          hidden: hidden,
          hiddenAt: DateTime.tryParse('${d['hiddenAt'] ?? ''}'),
          referenceAt: account.referenceAt)) {
        continue;
      }
      final amount = d['amount'];
      final at = DateTime.tryParse('${d['date']}');
      if (amount is! num || at == null) continue;
      final satang = Money.fromBaht(amount);
      final expense = d['isExpense'] == 1 || d['isExpense'] == true;
      entries.add(FillEntry(
        signedSatang: expense ? -satang : satang,
        at: at,
        splitFrom: d['splitFrom']?.toString(),
        hidden: hidden,
      ));
    }
    final p = plan(
      referenceSatang: account.referenceBalanceSatang,
      referenceAt: account.referenceAt,
      fillId: fillId,
      entries: entries,
    );
    final now = balanceNow(
      referenceSatang: account.referenceBalanceSatang,
      referenceAt: account.referenceAt,
      fillId: fillId,
      entries: entries,
    );
    final ref = _col.doc(fillId);
    if (p == null) {
      // (A fill left under an old name after a rename is not in this query;
      // the main page's [reconcile] finds it by id and removes it.)
      if (existing != null) await ref.delete();
      return (plan: null, now: now);
    }
    final data = _dataFor(account, p);
    // Unchanged entries are not written again.
    final same = existing != null &&
        existing['amount'] == data['amount'] &&
        existing['date'] == data['date'] &&
        existing['isExpense'] == data['isExpense'] &&
        !TransactionModel.inTrash(existing);
    if (!same) await ref.set(data);
    return (plan: p, now: now);
  }

  /// [sync] for several accounts; one failure does not stop the others.
  static Future<void> syncAll(Iterable<PaymentAccount> accounts) async {
    for (final a in accounts) {
      try {
        await sync(a);
      } catch (error) {
        debugPrint('Could not balance account ${a.name}: $error');
      }
    }
  }
}
