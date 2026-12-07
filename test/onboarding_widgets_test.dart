import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:keeptang/models/payment_account.dart';
import 'package:keeptang/onboarding/account_donut.dart';
import 'package:keeptang/onboarding/onboarding_state.dart';
import 'package:keeptang/onboarding/onboarding_widgets.dart';
import 'package:keeptang/screens/add_transaction_sheet.dart';
import 'package:keeptang/utils/l10n.dart';
import 'package:keeptang/widgets/app_logo.dart';
import 'package:keeptang/widgets/scramble_text.dart';
import 'package:keeptang/widgets/pen_writing_loader.dart';

Widget host(Widget child) => MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: Center(child: child))),
    );

void main() {
  scrambleTests();
  sheetTests();
  testWidgets('pen loader animates and shows progress', (tester) async {
    await tester.pumpWidget(host(const PenWritingLoader(
        progress: .4, label: 'Reading', detail: '2 / 5')));
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('Reading'), findsOneWidget);
    final bar = tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, .4);
    expect(tester.takeException(), isNull);
  });

  testWidgets('donut lists every account and handles all-zero balances',
      (tester) async {
    PaymentDraft d(String id, String name, int sat) => PaymentDraft(
        id: id,
        type: PaymentAccountType.bank,
        name: name,
        bankName: 'KBank',
        balanceSatang: sat);
    await tester.pumpWidget(host(AccountDonut(
        accounts: [d('1', 'Main', 10000), d('2', 'Save', 30000)])));
    expect(find.text('Main'), findsOneWidget);
    expect(find.text('25%  '), findsOneWidget);
    await tester.pumpWidget(host(AccountDonut(accounts: [d('1', 'Zero', 0)])));
    await tester.pump();
    expect(find.text('Zero'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('account card and bare logo render', (tester) async {
    await tester.pumpWidget(host(const Column(children: [
      AccountCard(
          type: PaymentAccountType.cash, name: 'Cash', balanceText: '฿0.00'),
      BareLogo(size: 80),
    ])));
    await tester.pump();
    expect(find.text('Cash'), findsOneWidget);
    expect(find.byType(BareLogo), findsOneWidget);
    // The bare logo has no green tile behind it.
    expect(find.byType(AppLogo), findsNothing);
  });
}

void scrambleTests() {
  testWidgets('scramble text rolls then lands on the new text within 0.5s',
      (tester) async {
    final text = ValueNotifier('Hello world');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder<String>(
          valueListenable: text,
          builder: (_, v, __) => ScrambleText(v),
        ),
      ),
    ));
    expect(find.text('Hello world'), findsOneWidget);
    text.value = 'สวัสดีชาวโลก';
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    // Mid-roll the final string is not yet shown as one piece.
    expect(find.text('สวัสดีชาวโลก'), findsNothing);
    await tester.pump(const Duration(milliseconds: 460));
    await tester.pump();
    expect(find.text('สวัสดีชาวโลก'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long strings skip the effect instead of lagging',
      (tester) async {
    final text = ValueNotifier('a' * 80);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder<String>(
          valueListenable: text,
          builder: (_, v, __) => ScrambleText(v),
        ),
      ),
    ));
    text.value = 'b' * 80;
    await tester.pump();
    expect(find.text('b' * 80), findsOneWidget);
  });
}

void sheetTests() {
  Future<void> open(WidgetTester tester, List<NewTransaction> saved,
      {TxKind kind = TxKind.expense}) async {
    await initializeDateFormatting('th');
    await initializeDateFormatting('en');
    tester.view.physicalSize = const Size(900, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showAddTransactionSheet(
                ctx,
                initialKind: kind,
                categories: const [
                  SheetOption('Food', Icons.restaurant, Colors.orange),
                ],
                payments: const [
                  SheetOption('KBank', Icons.account_balance, Colors.green),
                  SheetOption('Cash', Icons.payments, Colors.teal),
                ],
                onSave: (t) async => saved.add(t),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets(
      'add sheet validates amount and title, then saves with the reference',
      (tester) async {
    final saved = <NewTransaction>[];
    await open(tester, saved);
    await tester.tap(find.text(T.get('save')));
    await tester.pump();
    expect(find.text(T.get('obBalanceInvalid')), findsOneWidget);
    expect(find.text(T.get('titleRequired')), findsOneWidget);
    expect(saved, isEmpty);

    // Fields: amount, title, reference.
    await tester.enterText(find.byType(TextField).at(0), '120.50');
    await tester.enterText(find.byType(TextField).at(1), 'Lunch');
    await tester.enterText(find.byType(TextField).at(2), 'ref123abc');
    await tester.tap(find.text(T.get('save')));
    await tester.pumpAndSettle();
    expect(saved.single.amount, 120.5);
    expect(saved.single.title, 'Lunch');
    expect(saved.single.reference, 'ref123abc');
    expect(saved.single.kind, TxKind.expense);
    expect(saved.single.payment, 'KBank');
  });

  testWidgets('transfer needs two different accounts and keeps the reference',
      (tester) async {
    final saved = <NewTransaction>[];
    await open(tester, saved, kind: TxKind.transfer);
    await tester.enterText(find.byType(TextField).at(0), '500');
    await tester.tap(find.text('KBank').last); // destination = KBank (same)
    await tester.pump();
    await tester.tap(find.text(T.get('confirmTransfer')));
    await tester.pump();
    expect(find.text(T.get('transferSameAccount')), findsOneWidget);
    await tester.tap(find.text('Cash').last);
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(2), 'TX9');
    await tester.tap(find.text(T.get('confirmTransfer')));
    await tester.pumpAndSettle();
    expect(saved.single.kind, TxKind.transfer);
    expect(saved.single.payment, 'KBank');
    expect(saved.single.toPayment, 'Cash');
    expect(saved.single.reference, 'TX9');
  });
}
