import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/models/payment_account.dart';
import 'package:keeptang/utils/app_theme.dart';
import 'package:keeptang/widgets/new_accounts_sheet.dart';

void main() {
  final drafts = [
    NewAccountDraft(
        bankName: 'KBank',
        type: PaymentAccountType.bank,
        suggestedName: 'KBank',
        slipCount: 3,
        outSatang: 120000),
    NewAccountDraft(
        bankName: 'TrueMoney',
        type: PaymentAccountType.eWallet,
        suggestedName: 'TrueMoney',
        slipCount: 1,
        inSatang: 5000),
  ];

  /// Opens the sheet; the returned function gives what it closed with.
  Future<Future<List<PaymentAccount>?> Function()> pumpSheet(
      WidgetTester tester,
      {Size size = const Size(412, 915),
      double textScale = 1,
      double navBar = 0}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.view.padding = FakeViewPadding(bottom: navBar);
    tester.view.viewPadding = FakeViewPadding(bottom: navBar);
    addTearDown(tester.view.reset);
    late Future<List<PaymentAccount>?> result;
    await tester.pumpWidget(MaterialApp(
      theme: AppThemes.lightTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => result =
                  showNewAccountsSheet(ctx, drafts: drafts, existing: const []),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return () => result;
  }

  testWidgets('shows how many accounts and switches between them',
      (tester) async {
    await pumpSheet(tester);
    expect(find.text('เพิ่มบัญชีใหม่ 2 บัญชี'), findsOneWidget);
    expect(find.text('บัญชี 1 จาก 2'), findsOneWidget);
    expect(find.text('จากสลิป 3 ใบ'), findsOneWidget);

    // Tapping the second pill in the strip jumps to it.
    await tester.tap(find.text('TrueMoney').first);
    await tester.pumpAndSettle();
    expect(find.text('บัญชี 2 จาก 2'), findsOneWidget);
    expect(find.text('จากสลิป 1 ใบ'), findsOneWidget);

    // Swiping back returns to the first.
    await tester.drag(find.text('บัญชี 2 จาก 2'), const Offset(400, 0));
    await tester.pumpAndSettle();
    expect(find.text('บัญชี 1 จาก 2'), findsOneWidget);
  });

  testWidgets('saving with a missing balance jumps to it and saves nothing',
      (tester) async {
    final result = await pumpSheet(tester);
    // Fill the first balance, move to the last page, leave it empty.
    await tester.enterText(find.byType(TextField).at(1), '1000');
    await tester.tap(find.text('บัญชีถัดไป'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('เพิ่ม 2 บัญชีแล้วบันทึก'));
    await tester.pumpAndSettle();
    expect(find.text('บัญชี 2 จาก 2'), findsOneWidget);
    expect(find.text('กรอกจำนวนเงินให้ถูกต้อง (ทศนิยมไม่เกิน 2 ตำแหน่ง)'),
        findsOneWidget);
    expect(find.byType(NewAccountsSheet), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, '50');
    await tester.tap(find.text('เพิ่ม 2 บัญชีแล้วบันทึก'));
    await tester.pumpAndSettle();
    final accounts = await result();
    expect(accounts!.map((a) => a.name), ['KBank', 'TrueMoney']);
    expect(accounts.map((a) => a.referenceBalanceSatang), [100000, 5000]);
    expect(accounts.last.type, PaymentAccountType.eWallet);
    expect(accounts.every((a) => a.createdFromSlip), isTrue);
  });

  testWidgets('the buttons stay above the system navigation bar',
      (tester) async {
    const height = 915.0, navBar = 48.0;
    await pumpSheet(tester, navBar: navBar);
    for (final label in ['บัญชีถัดไป', 'ยกเลิก']) {
      final rect = tester.getRect(find.text(label));
      expect(rect.bottom, lessThanOrEqualTo(height - navBar),
          reason: '"$label" is under the navigation bar');
    }
  });

  testWidgets('two accounts cannot get the same name', (tester) async {
    await pumpSheet(tester);
    await tester.enterText(find.byType(TextField).at(0), 'TrueMoney');
    await tester.enterText(find.byType(TextField).at(1), '1');
    await tester.tap(find.text('บัญชีถัดไป'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '1');
    await tester.tap(find.text('เพิ่ม 2 บัญชีแล้วบันทึก'));
    await tester.pumpAndSettle();
    expect(find.text('บัญชี 1 จาก 2'), findsOneWidget);
    expect(find.byType(NewAccountsSheet), findsOneWidget);
  });

  for (final (name, size, scale) in [
    ('small phone', const Size(320, 568), 1.0),
    ('phone, largest text', const Size(412, 915), 2.0),
  ]) {
    testWidgets('fits on a $name', (tester) async {
      await pumpSheet(tester, size: size, textScale: scale);
      expect(tester.takeException(), isNull);
      // The page with the fields has room to be read and scrolled.
      expect(tester.getSize(find.byType(PageView)).height, greaterThan(200));
    });
  }
}
