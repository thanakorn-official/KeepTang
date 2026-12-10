import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/models/payment_account.dart';
import 'package:keeptang/services/balance_calculator.dart';
import 'package:keeptang/services/slips/duplicate_detector.dart';
import 'package:keeptang/services/slips/slip_import_planner.dart';
import 'package:keeptang/services/slips/slip_ocr_parser.dart';
import 'package:keeptang/services/slips/slip_party_extractor.dart';
import 'package:keeptang/utils/money.dart';

PaymentAccount acct(String id, String name, String? bank, {String? suffix}) =>
    PaymentAccount(
      id: id,
      ownerScope: 'guest:g',
      type: PaymentAccountType.bank,
      name: name,
      bankName: bank,
      accountSuffix: suffix,
      referenceBalanceSatang: 0,
      referenceAt: DateTime(2026, 1, 1),
    );

void main() {
  group('Money', () {
    test('parses valid THB input to satang', () {
      expect(Money.parse('0'), 0);
      expect(Money.parse('1,234.5'), 123450);
      expect(Money.parse('฿ 50'), 5000);
      expect(Money.parse('0.07'), 7);
    });
    test('rejects invalid input', () {
      for (final bad in ['', 'abc', '1.234', '-5', '1e3', '12.', '.5', '--1']) {
        expect(Money.parse(bad), isNull, reason: bad);
      }
      expect(Money.parse('1000000000'), isNull); // over the cap
    });
    test('negative only when allowed', () {
      expect(Money.parse('-5', allowNegative: true), -500);
    });
    test('formats with grouping and no float error', () {
      expect(Money.format(123456789), '1,234,567.89');
      expect(Money.format(-5), '-0.05');
      expect(Money.fromBaht(0.1 + 0.2), 30); // 0.30000000000000004
      expect(Money.fromBaht(19.99), 1999);
    });
  });

  group('BalanceCalculator', () {
    final ref = DateTime(2026, 6, 10);
    LedgerEntry e(int day, int amount, {String? t}) => LedgerEntry(
        accountId: 'a',
        at: DateTime(2026, 6, day),
        signedSatang: amount,
        transferId: t);

    test('historical = current - later income + later expenses', () {
      final r = BalanceCalculator.balanceAt(
        referenceBalanceSatang: 100000, // 1,000.00 now
        referenceAt: ref,
        at: DateTime(2026, 6, 1),
        entries: [e(3, 50000), e(5, -20000)], // +500 income, -200 expense
        historyComplete: true,
      );
      expect(r.satang, 100000 - 50000 + 20000);
      expect(r.estimated, isFalse);
    });
    test('entries before the date are not applied; none are added on top', () {
      final r = BalanceCalculator.balanceAt(
        referenceBalanceSatang: 100000,
        referenceAt: ref,
        at: DateTime(2026, 6, 8),
        entries: [e(3, 50000), e(5, -20000)],
        historyComplete: true,
      );
      expect(r.satang, 100000);
    });
    test('incomplete history is flagged estimated', () {
      final r = BalanceCalculator.balanceAt(
        referenceBalanceSatang: 1,
        referenceAt: ref,
        at: ref,
        entries: const [],
        historyComplete: false,
      );
      expect(r.estimated, isTrue);
    });
    test('own transfers are excluded from cash flow and must cancel', () {
      final legs = [e(2, -10000, t: 'x'), e(2, 10000, t: 'x'), e(4, -300)];
      expect(BalanceCalculator.netCashFlow(legs), -300);
      expect(BalanceCalculator.transfersBalanced(legs), isTrue);
      expect(
          BalanceCalculator.transfersBalanced([e(2, -10000, t: 'x')]), isFalse);
    });
  });

  group('DuplicateDetector', () {
    final at = DateTime(2026, 6, 10, 12, 30);
    DuplicateProbe p({
      int amount = 10000,
      String? ref,
      String? acct,
      String? party,
      DateTime? when,
      bool hasTime = true,
    }) =>
        DuplicateProbe(
            amountSatang: amount,
            at: when ?? at,
            referenceNumber: ref,
            accountName: acct,
            counterparty: party,
            hasTime: hasTime);

    test('same reference + amount is a duplicate', () {
      final r = DuplicateDetector.check(
          p(ref: '0123456789AB'), [p(ref: '0123-4567-89ab')]);
      expect(r.verdict, DuplicateVerdict.duplicate);
    });
    test('different references are distinct even if amount and time match', () {
      final r = DuplicateDetector.check(
          p(ref: 'AAAAAA111111'), [p(ref: 'BBBBBB222222')]);
      expect(r.verdict, DuplicateVerdict.unique);
    });
    test('same reference but different amount needs review', () {
      final r = DuplicateDetector.check(
          p(ref: 'AAAAAA111111', amount: 1), [p(ref: 'AAAAAA111111')]);
      expect(r.verdict, DuplicateVerdict.ambiguous);
    });
    test('amount + same day alone is ambiguous, never auto-skipped', () {
      final r = DuplicateDetector.check(p(), [p()]);
      expect(r.verdict, DuplicateVerdict.ambiguous);
    });
    test('time + account + party agreement without reference is duplicate', () {
      final r = DuplicateDetector.check(
        p(acct: 'KBank', party: 'Somchai'),
        [
          p(
              acct: 'kbank',
              party: 'somchai',
              when: at.add(const Duration(seconds: 20)))
        ],
      );
      expect(r.verdict, DuplicateVerdict.duplicate);
    });
    test('different account is not a match', () {
      final r = DuplicateDetector.check(p(acct: 'KBank'), [p(acct: 'SCB')]);
      expect(r.verdict, DuplicateVerdict.unique);
    });
    test('different amount or day is unique', () {
      expect(DuplicateDetector.check(p(), [p(amount: 5)]).verdict,
          DuplicateVerdict.unique);
      expect(
          DuplicateDetector.check(
              p(), [p(when: at.add(const Duration(days: 1)))]).verdict,
          DuplicateVerdict.unique);
    });
  });

  group('SlipPartyExtractor', () {
    test('finds banks, parties and account suffix', () {
      final r = SlipPartyExtractor.extract(
          'โอนเงินสำเร็จ\nจาก\nนาย สมชาย ใจดี\nธนาคารกสิกรไทย\nxxx-x-x1234-x\nไปยัง\nนางสาว มาลี รักดี\nธนาคารไทยพาณิชย์\n');
      expect(r.sourceBank, 'KBank');
      expect(r.destinationBank, 'SCB');
      expect(r.sender, 'สมชาย ใจดี');
      expect(r.recipient, 'มาลี รักดี');
      expect(r.senderAccountSuffix, '1234');
    });
    test('issuer bank comes from the header, not the counterparty', () {
      final r = SlipPartyExtractor.extract(
          'K PLUS\nโอนเงินสำเร็จ\nจาก\nนาย ก\nไปยัง\nนาย ข\nธนาคารไทยพาณิชย์');
      expect(r.issuerBank, 'KBank');
      expect(SlipPartyExtractor.detectIssuer('พร้อมเพย์ 100 บาท'), isNull);
      expect(SlipPartyExtractor.detectIssuer('hello'), isNull);
    });
    test('returns nulls when nothing is recognisable', () {
      final r = SlipPartyExtractor.extract('hello world');
      expect(r.sourceBank, isNull);
      expect(r.incoming, isNull);
    });
  });

  group('SlipImportPlanner', () {
    SlipOcrResult ocr(
            {double? amount = 100,
            String? ref = 'REF123456789',
            bool time = true}) =>
        SlipOcrResult(
          title: 'Shop',
          amount: amount,
          date: DateTime(2026, 6, 10, 12, 0),
          hasTime: time,
          transactionNumber: ref,
          looksLikeTransferSlip: true,
        );
    const text = 'จาก\nนาย ก\nกสิกรไทย\nไปยัง\nนาย ข\nไทยพาณิชย์';

    test('non-slip images are ignored, not turned into transactions', () {
      final r = SlipImportPlanner.plan(
        ocr: const SlipOcrResult(amount: 5),
        rawText: '',
        accounts: [],
        existing: [],
        fallbackAt: DateTime(2026),
      );
      expect(r.status, SlipStatus.notSlip);
    });
    test('paying a friend who banks where I do is an expense, not a transfer',
        () {
      final r = SlipImportPlanner.plan(
        ocr: ocr(),
        rawText: text,
        accounts: [acct('1', 'K', 'KBank'), acct('2', 'S', 'SCB')],
        existing: [],
        fallbackAt: DateTime(2026),
      );
      expect(r.kind, SlipKind.expense);
      expect(r.fromAccount?.id, '1');
      expect(r.toAccount, isNull);
    });
    test('own account (same name or suffix) matched => transfer', () {
      const own =
          'จาก\nนาย ก\nกสิกรไทย\nไปยัง\nนาย ก\nxxx-x-x5678-x\nไทยพาณิชย์';
      final r = SlipImportPlanner.plan(
        ocr: ocr(),
        rawText: own,
        accounts: [acct('1', 'K', 'KBank'), acct('2', 'S', 'SCB')],
        existing: [],
        fallbackAt: DateTime(2026),
      );
      expect(r.kind, SlipKind.transfer);
      expect(r.fromAccount?.id, '1');
      expect(r.toAccount?.id, '2');
    });
    test('header bank is used as the source when the body names none', () {
      final r = SlipImportPlanner.plan(
        ocr: ocr(),
        rawText: 'K PLUS\nโอนเงินสำเร็จ\nไปยัง\nนาย ข\nไทยพาณิชย์',
        accounts: [],
        existing: [],
        fallbackAt: DateTime(2026),
      );
      expect(r.kind, SlipKind.expense);
      expect(r.newFromAccount?.bankName, 'KBank');
      expect(r.issuerBank, 'KBank');
    });
    test('Latin keywords need whole words ("bayside" is not Krungsri)', () {
      expect(SlipPartyExtractor.detectBank('Bayside Cafe'), isNull);
      expect(SlipPartyExtractor.detectBank('BAY'), 'Krungsri');
      expect(SlipPartyExtractor.detectBank('กรุงเทพมหานคร 10110'), isNull);
    });
    test('only source matched => expense, existing account reused', () {
      final r = SlipImportPlanner.plan(
        ocr: ocr(),
        rawText: text,
        accounts: [acct('1', 'K', 'KBank')],
        existing: [],
        fallbackAt: DateTime(2026),
      );
      expect(r.kind, SlipKind.expense);
      expect(r.fromAccount?.id, '1');
      expect(r.newFromAccount, isNull);
    });
    test('unknown bank account is proposed as bank, never cash', () {
      final r = SlipImportPlanner.plan(
        ocr: ocr(),
        rawText: text,
        accounts: [],
        existing: [],
        fallbackAt: DateTime(2026),
      );
      expect(r.newFromAccount?.bankName, 'KBank');
      expect(r.newFromAccount?.type, PaymentAccountType.bank);
    });
    test('slips of one bank are merged into one account', () {
      final r = SlipImportPlanner.plan(
        ocr: ocr(),
        rawText: text,
        accounts: [acct('1', 'K1', 'KBank'), acct('2', 'K2', 'KBank')],
        existing: [],
        fallbackAt: DateTime(2026),
      );
      expect(r.fromAccount?.id, '1');
    });
    test('a matching account suffix still picks that account of the bank', () {
      final r = SlipImportPlanner.plan(
        ocr: ocr(),
        rawText:
            'จาก\nนาย ก\nกสิกรไทย\nxxx-x-x0597-x\nไปยัง\nนาย ข\nไทยพาณิชย์',
        accounts: [
          acct('1', 'K1', 'KBank', suffix: '1111'),
          acct('2', 'K2', 'KBank', suffix: '0597'),
        ],
        existing: [],
        fallbackAt: DateTime(2026),
      );
      expect(r.fromAccount?.id, '2');
    });
    test('the logo names the bank only when the text does not', () {
      SlipImportCandidate plan(String raw, String? logo) =>
          SlipImportPlanner.plan(
            ocr: ocr(),
            rawText: raw,
            accounts: [],
            existing: [],
            fallbackAt: DateTime(2026),
            logoBank: logo,
          );
      final unread = plan('', null);
      expect(unread.reviewReasons, contains(ReviewReason.directionUnknown));
      expect(unread.newFromAccount, isNull);

      final byLogo = plan('', 'KBank');
      expect(byLogo.issuerBank, 'KBank');
      expect(byLogo.newFromAccount?.bankName, 'KBank');
      expect(
          byLogo.reviewReasons, isNot(contains(ReviewReason.directionUnknown)));

      // Readable text wins over the logo.
      final byText = plan('กรุงไทย\nจาก\nนาย ก', 'KBank');
      expect(byText.issuerBank, 'Krungthai');
    });
    test('a new bank is proposed once, without an account suffix', () {
      final r = SlipImportPlanner.plan(
        ocr: ocr(),
        rawText: text,
        accounts: [],
        existing: [],
        fallbackAt: DateTime(2026),
      );
      expect(r.newFromAccount?.bankName, 'KBank');
      expect(r.newFromAccount?.accountSuffix, isNull);
    });
    test('missing amount / reference / time are marked for review', () {
      final r = SlipImportPlanner.plan(
        ocr: ocr(amount: null, ref: null, time: false),
        rawText: text,
        accounts: [],
        existing: [],
        fallbackAt: DateTime(2026),
      );
      expect(r.status, SlipStatus.needsReview);
      expect(
          r.reviewReasons,
          containsAll([
            ReviewReason.missingAmount,
            ReviewReason.noReference,
            ReviewReason.missingTime,
          ]));
    });
    test('known reference is skipped as duplicate; ambiguous is flagged', () {
      final dup = SlipImportPlanner.plan(
        ocr: ocr(),
        rawText: text,
        accounts: [],
        existing: [
          DuplicateProbe(
              amountSatang: 10000,
              at: DateTime(2026, 6, 10),
              referenceNumber: 'REF123456789')
        ],
        fallbackAt: DateTime(2026),
      );
      expect(dup.status, SlipStatus.duplicate);
      final amb = SlipImportPlanner.plan(
        ocr: ocr(ref: null),
        rawText: text,
        accounts: [],
        existing: [
          DuplicateProbe(amountSatang: 10000, at: DateTime(2026, 6, 10, 9))
        ],
        fallbackAt: DateTime(2026),
      );
      expect(amb.status, SlipStatus.needsReview);
      expect(amb.reviewReasons, contains(ReviewReason.possibleDuplicate));
    });
  });
}
