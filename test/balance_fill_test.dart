import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/models/payment_account.dart';
import 'package:keeptang/models/transaction_model.dart';
import 'package:keeptang/services/balance_fill_service.dart';

void main() {
  final now = DateTime(2026, 12, 10, 12);
  const fillId = 'fill-acc1';

  group('staleFills (the main page keeps carried balances right)', () {
    final account = PaymentAccount(
      id: 'acc1',
      ownerScope: 'guest:test',
      type: PaymentAccountType.eWallet,
      name: 'PaoTang',
      referenceBalanceSatang: 0,
      referenceAt: now,
    );
    TransactionModel tx(String id, double baht, DateTime at,
            {bool expense = true,
            String payment = 'PaoTang',
            String fillFor = '',
            bool hidden = false,
            DateTime? hiddenAt}) =>
        TransactionModel(
          id: id,
          title: id,
          amount: baht,
          date: at,
          isExpense: expense,
          category: 'x',
          paymentMethod: payment,
          balanceFillFor: fillFor,
          hiddenFromDashboard: hidden,
          hiddenAt: hiddenAt,
        );
    final slipAt = DateTime(2026, 12, 5, 9);
    final fillAt = slipAt.subtract(const Duration(minutes: 1));
    final rightFill = tx(fillId, 100, fillAt, expense: false, fillFor: 'acc1');

    test('a fill that already adds up is left alone', () {
      expect(
        BalanceFillService.staleFills(
            [account], [tx('lunch', 100, slipAt), rightFill]),
        isEmpty,
      );
    });

    test('an entry added before the typed balance makes the fill grow', () {
      final changes = BalanceFillService.staleFills([
        account
      ], [
        tx('lunch', 100, slipAt),
        tx('forgotten', 100, DateTime(2026, 12, 6)),
        rightFill,
      ]);
      expect(changes, hasLength(1));
      expect(changes.single.plan!.amountSatang, 20000);
      expect(changes.single.plan!.isExpense, isFalse);
    });

    test('a fill no longer needed is removed', () {
      final changes = BalanceFillService.staleFills([account], [rightFill]);
      expect(changes, hasLength(1));
      expect(changes.single.plan, isNull);
    });

    test('a fill left under an old account name is rewritten', () {
      final changes = BalanceFillService.staleFills([
        account
      ], [
        tx('lunch', 100, slipAt),
        tx(fillId, 100, fillAt,
            expense: false, fillFor: 'acc1', payment: 'Old name'),
      ]);
      expect(changes, hasLength(1));
      expect(changes.single.plan!.amountSatang, 10000);
    });

    test('entries after the balance do not count', () {
      expect(
        BalanceFillService.staleFills([
          account
        ], [
          tx('lunch', 100, slipAt),
          tx('tonight', 40, now.add(const Duration(hours: 6))),
          tx('hidden tonight', 70, now.add(const Duration(hours: 7)),
              hidden: true),
          rightFill,
        ]),
        isEmpty,
      );
    });

    test('an entry already hidden when the balance was typed is left out', () {
      // PaoTang: typed 44 with an old +100 entry hidden at the time. The
      // fill must not turn into -100 for it.
      expect(
        BalanceFillService.staleFills([
          account
        ], [
          tx('lunch', 100, slipAt),
          tx('old refund', 100, DateTime(2026, 12, 4),
              expense: false, hidden: true),
          tx('hidden before', 30, DateTime(2026, 12, 3),
              hidden: true, hiddenAt: now.subtract(const Duration(days: 1))),
          rightFill,
        ]),
        isEmpty,
      );
    });

    test(
        'hiding an old entry after the balance leaves the fill alone, so the '
        'balance drops', () {
      final hidden = [
        tx('lunch', 100, slipAt,
            hidden: true, hiddenAt: now.add(const Duration(hours: 1))),
        rightFill,
      ];
      expect(BalanceFillService.staleFills([account], hidden), isEmpty);
      // The dashboard leaves the hidden lunch out: 100 in, nothing out.
      final balance = hidden
          .where((t) => !t.hiddenFromDashboard)
          .fold<double>(0, (b, t) => b + (t.isExpense ? -t.amount : t.amount));
      expect(balance, 100);
    });

    test('entries hidden since the balance was typed leave the balance now',
        () {
      expect(
        BalanceFillService.balanceNow(
          referenceSatang: 0,
          referenceAt: now,
          fillId: fillId,
          entries: [
            FillEntry(
                signedSatang: -4000,
                at: now.add(const Duration(hours: 1)),
                hidden: true),
            FillEntry(
                signedSatang: -1000, at: now.add(const Duration(hours: 2))),
            // An older lunch hidden after the balance: its 100 comes back.
            FillEntry(
                signedSatang: -10000,
                at: now.subtract(const Duration(days: 1)),
                hidden: true),
          ],
        ),
        9000,
      );
    });
  });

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

  test('a manual account with no slips gets its whole balance as the fill', () {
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

  test('parts split off the fill are counted, so the money is not doubled', () {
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

  group('balanceNow (what the accounts page shows)', () {
    test('the typed balance plus what moved after it', () {
      expect(
        BalanceFillService.balanceNow(
          referenceSatang: 200000,
          referenceAt: now,
          fillId: fillId,
          entries: [
            // Already inside the typed balance.
            FillEntry(signedSatang: 50000, at: DateTime(2026, 12, 1)),
            FillEntry(
                signedSatang: -7000, at: now.add(const Duration(hours: 2))),
            FillEntry(signedSatang: 1500, at: now.add(const Duration(days: 1))),
          ],
        ),
        200000 - 7000 + 1500,
      );
    });

    test('nothing after the typed balance leaves it as typed', () {
      expect(
        BalanceFillService.balanceNow(
          referenceSatang: 123456,
          referenceAt: now,
          fillId: fillId,
          entries: [FillEntry(signedSatang: -9999, at: now)],
        ),
        123456,
      );
    });

    test('parts split off the carried balance are not counted twice', () {
      expect(
        BalanceFillService.balanceNow(
          referenceSatang: 500000,
          referenceAt: now,
          fillId: fillId,
          entries: [
            FillEntry(
                signedSatang: 1000000,
                at: now.add(const Duration(days: 3)),
                splitFrom: fillId),
          ],
        ),
        500000,
      );
    });
  });
}
