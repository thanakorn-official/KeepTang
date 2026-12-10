enum DuplicateVerdict { unique, duplicate, ambiguous }

class DuplicateProbe {
  const DuplicateProbe({
    required this.amountSatang,
    required this.at,
    this.hasTime = true,
    this.referenceNumber,
    this.accountName,
    this.counterparty,
  });

  final int amountSatang;
  final DateTime at;

  /// False when the slip only had a date, so `at` carries no real clock time.
  final bool hasTime;
  final String? referenceNumber;
  final String? accountName;
  final String? counterparty;
}

class DuplicateResult {
  const DuplicateResult(this.verdict, this.reason, {this.matchIndex});
  final DuplicateVerdict verdict;

  /// Machine-readable reason, e.g. `reference`, `time+account+party`.
  final String reason;
  final int? matchIndex;
}

class DuplicateDetector {
  DuplicateDetector._();

  static String normalizeReference(String? value) =>
      (value ?? '').toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

  static String _normalizeText(String? value) =>
      (value ?? '').toLowerCase().replaceAll(RegExp(r'\s+'), '');

  /// Compares a candidate against existing transactions.
  ///
  /// * Same reference number + same amount => duplicate.
  /// * Different non-empty references => unique (distinct bank transactions).
  /// * Without a usable reference, an exact-time match needs the account AND
  ///   a counterparty/title to agree before it is auto-skipped.
  /// * Amount and date alone are never enough to skip: they are `ambiguous`
  ///   and must be reviewed by the user, never silently discarded.
  static DuplicateResult check(
    DuplicateProbe candidate,
    List<DuplicateProbe> existing,
  ) {
    final ref = normalizeReference(candidate.referenceNumber);
    DuplicateResult? ambiguous;

    for (var i = 0; i < existing.length; i++) {
      final other = existing[i];
      final otherRef = normalizeReference(other.referenceNumber);
      final sameAmount = other.amountSatang == candidate.amountSatang;

      if (ref.length >= 6 && otherRef.length >= 6) {
        if (ref == otherRef) {
          return sameAmount
              ? DuplicateResult(DuplicateVerdict.duplicate, 'reference',
                  matchIndex: i)
              : DuplicateResult(DuplicateVerdict.ambiguous, 'reference-amount',
                  matchIndex: i);
        }
        continue; // two different bank references are two transactions
      }

      if (!sameAmount) continue;
      final sameDay = other.at.year == candidate.at.year &&
          other.at.month == candidate.at.month &&
          other.at.day == candidate.at.day;
      if (!sameDay) continue;

      final accountKnown = _normalizeText(candidate.accountName).isNotEmpty &&
          _normalizeText(other.accountName).isNotEmpty;
      final sameAccount = !accountKnown ||
          _normalizeText(candidate.accountName) ==
              _normalizeText(other.accountName);
      if (!sameAccount) continue;

      final partyA = _normalizeText(candidate.counterparty);
      final partyB = _normalizeText(other.counterparty);
      final samePartyKnown =
          partyA.isNotEmpty && partyB.isNotEmpty && partyA == partyB;
      final timeClose = candidate.hasTime &&
          other.hasTime &&
          other.at.difference(candidate.at).abs() <= const Duration(minutes: 1);

      if (timeClose && accountKnown && samePartyKnown) {
        return DuplicateResult(DuplicateVerdict.duplicate, 'time+account+party',
            matchIndex: i);
      }
      ambiguous ??= DuplicateResult(DuplicateVerdict.ambiguous, 'amount+day',
          matchIndex: i);
    }
    return ambiguous ?? const DuplicateResult(DuplicateVerdict.unique, 'none');
  }
}
