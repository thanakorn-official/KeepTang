import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/services/balance_fill_service.dart';

void main() {
  final now = DateTime(2026, 12, 10, 12);
  const fillId = 'fill-acc1';

  test('balance 5,000, expense slips 20,000, income slips 1,000 → 24,000 in',
      () {
    final p = BalanceFillService.plan(
      referenceSatang: 500000,
      referenceAt: now,
      fillId: fillId,
      entries: [
        FillEntry(signedSatang: -2000000, at: DateTime(2026, 11, 2)),
        FillEntry(signedSatang: 100000, at: DateTime(2026, 11, 5)),
      ],
    )!;
    expect(p.amountSatang, 2400000);
    expect(p.isExpense, isFalse);
    // Just before the oldest slip.
    expect(p.at, DateTime(2026, 11, 2).subtract(const Duration(minutes: 1)));
  });

  test('a manual account with no slips gets its whole balance as the fill',
      () {
    final p = BalanceFillService.plan(
      referenceSatang: 500000,
      referenceAt: now,
      fillId: fillId,
      entries: const [],
    )!;
    expect(p.amountSatang, 500000);
    expect(p.isExpense, isFalse);
  });

  test('entries already adding up need no fill', () {
    expect(
      BalanceFillService.plan(
        referenceSatang: 100000,
        referenceAt: now,
        fillId: fillId,
        entries: [FillEntry(signedSatang: 100000, at: DateTime(2026, 12, 1))],
      ),
      isNull,
    );
  });

  test('more income in slips than the balance → a spending fill', () {
    final p = BalanceFillService.plan(
      referenceSatang: 100000,
      referenceAt: now,
      fillId: fillId,
      entries: [FillEntry(signedSatang: 300000, at: DateTime(2026, 12, 1))],
    )!;
    expect(p.amountSatang, 200000);
    expect(p.isExpense, isTrue);
  });

  test('entries after the balance date do not change the fill', () {
    final p = BalanceFillService.plan(
      referenceSatang: 500000,
      referenceAt: now,
      fillId: fillId,
      entries: [
        FillEntry(signedSatang: -10000, at: now.add(const Duration(days: 1))),
      ],
    )!;
    expect(p.amountSatang, 500000);
  });

  test('parts split off the fill are counted, so the money is not doubled',
      () {
    final p = BalanceFillService.plan(
      referenceSatang: 500000,
      referenceAt: now,
      fillId: fillId,
      entries: [
        FillEntry(signedSatang: -2000000, at: DateTime(2026, 11, 2)),
        FillEntry(signedSatang: 100000, at: DateTime(2026, 11, 5)),
        // 10,000 salary split off the 24,000 fill, dated after the balance.
        FillEntry(
            signedSatang: 1000000,
            at: now.add(const Duration(days: 3)),
            splitFrom: fillId),
      ],
    )!;
    expect(p.amountSatang, 1400000);
  });
}
