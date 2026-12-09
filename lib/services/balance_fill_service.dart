import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/payment_account.dart';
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
  });

  /// Positive = money in, negative = money out.
  final int signedSatang;
  final DateTime at;

  /// Id of the entry this one was split off from, if any.
  final String? splitFrom;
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

  static CollectionReference<Map<String, dynamic>> get _col =>
      GuestService.activeDocument.collection('transactions');

  /// Recalculates and writes (or removes) the fill entry of [account].
  /// Returns the plan that was applied (null = no fill needed).
  static Future<FillPlan?> sync(PaymentAccount account) async {
    final fillId = idFor(account.id);
    final snap = await _col
        .where('paymentMethod', isEqualTo: account.name)
        .get()
        .timeout(const Duration(seconds: 20));
    final entries = <FillEntry>[];
    for (final doc in snap.docs) {
      if (doc.id == fillId) continue;
      final d = doc.data();
      if (d['deletedAt'] != null || d['hiddenFromDashboard'] == true) continue;
      final amount = d['amount'];
      final at = DateTime.tryParse('${d['date']}');
      if (amount is! num || at == null) continue;
      final satang = Money.fromBaht(amount);
      final expense = d['isExpense'] == 1 || d['isExpense'] == true;
      entries.add(FillEntry(
        signedSatang: expense ? -satang : satang,
        at: at,
        splitFrom: d['splitFrom']?.toString(),
      ));
    }
    final p = plan(
      referenceSatang: account.referenceBalanceSatang,
      referenceAt: account.referenceAt,
      fillId: fillId,
      entries: entries,
    );
    final ref = _col.doc(fillId);
    if (p == null) {
      await ref.delete();
      return null;
    }
    await ref.set({
      'title': T.get(p.isExpense ? 'balanceFillExpense' : 'balanceFillIncome'),
      'amount': Money.toBaht(p.amountSatang),
      'date': p.at.toIso8601String(),
      'isExpense': p.isExpense ? 1 : 0,
      'category': PaymentAccountStore.reservedName,
      'paymentMethod': account.name,
      'balanceFillFor': account.id,
      ...{'referenceNumber': '', 'transactionNo': ''},
    });
    return p;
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
