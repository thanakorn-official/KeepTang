/// A ledger movement on one account, in satang.
class LedgerEntry {
  const LedgerEntry({
    required this.accountId,
    required this.at,
    required this.signedSatang,
    this.transferId,
  });

  final String accountId;
  final DateTime at;

  /// Positive = income / transfer in, negative = expense / transfer out.
  final int signedSatang;

  /// Both legs of an own-account transfer share an id. A transfer moves
  /// money between accounts and must not count as income or expense.
  final String? transferId;
}

class HistoricalBalance {
  const HistoricalBalance({required this.satang, required this.estimated});
  final int satang;

  /// True when the account's history is not confirmed complete: the figure
  /// is an estimate, never a verified balance.
  final bool estimated;
}

class BalanceCalculator {
  BalanceCalculator._();

  /// Balance of an account at [at], derived backwards from the declared
  /// current balance:
  ///
  ///   balance(at) = reference - (sum of entries after [at] up to reference)
  ///
  /// i.e. `Current - later income + later expenses`. Entries are never added
  /// on top of the reference balance, so importing history cannot double
  /// count. Transfer legs are ordinary signed movements of their own account.
  static HistoricalBalance balanceAt({
    required int referenceBalanceSatang,
    required DateTime referenceAt,
    required DateTime at,
    required Iterable<LedgerEntry> entries,
    required bool historyComplete,
  }) {
    var later = 0;
    for (final e in entries) {
      if (e.at.isAfter(at) && !e.at.isAfter(referenceAt)) {
        later += e.signedSatang;
      }
    }
    return HistoricalBalance(
      satang: referenceBalanceSatang - later,
      estimated: !historyComplete,
    );
  }

  /// Net income/expense effect of [entries], ignoring both legs of own
  /// transfers (they cancel across accounts and are not real cash flow).
  static int netCashFlow(Iterable<LedgerEntry> entries) => entries
      .where((e) => e.transferId == null)
      .fold(0, (sum, e) => sum + e.signedSatang);

  /// True when every transfer id has exactly two legs that cancel out.
  static bool transfersBalanced(Iterable<LedgerEntry> entries) {
    final byTransfer = <String, List<int>>{};
    for (final e in entries) {
      if (e.transferId != null) {
        byTransfer.putIfAbsent(e.transferId!, () => []).add(e.signedSatang);
      }
    }
    return byTransfer.values
        .every((legs) => legs.length == 2 && legs[0] + legs[1] == 0);
  }
}
