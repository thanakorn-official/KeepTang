import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:keeptang/screens/add_transaction_sheet.dart';
import 'package:keeptang/services/smart_memory_service.dart';
import 'package:keeptang/widgets/dashboard_skeleton.dart';

/// Layout regressions: the add sheet and the loading skeleton must not
/// overflow on a small phone, a tablet, or with the largest system text.
void main() {
  const sizes = <String, Size>{
    'small phone': Size(320, 568),
    'phone': Size(412, 915),
    'tablet': Size(800, 1280),
  };

  Future<void> openSheet(WidgetTester tester, Size size, double scale) async {
    await initializeDateFormatting('th');
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final memory = SmartMemory()
      ..learn(
        title: 'ข้าวมันไก่',
        amountSatang: 5000,
        isExpense: true,
        at: DateTime(2026, 3, 2, 12),
        category: 'Food',
        payment: 'KBank',
      );
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(scale),
        ),
        child: child!,
      ),
      home: Builder(
        builder: (ctx) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => showAddTransactionSheet(
                ctx,
                memory: memory,
                categories: const [
                  SheetOption('Food', Icons.restaurant_rounded, Colors.orange),
                  SheetOption(
                      'Travel', Icons.directions_car_rounded, Colors.blue),
                ],
                payments: const [
                  SheetOption(
                      'KBank', Icons.account_balance_rounded, Colors.green),
                  SheetOption('Cash', Icons.payments_rounded, Colors.teal),
                ],
                onSave: (_) async {},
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

  for (final entry in sizes.entries) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('add sheet fits on ${entry.key} at ${scale}x text',
          (tester) async {
        await openSheet(tester, entry.value, scale);
        expect(tester.takeException(), isNull);
        // A long amount and title must not break the layout either.
        await tester.enterText(find.byType(TextField).first, '1234567.89');
        await tester.enterText(
            find.byType(TextField).at(1), 'ข้าวมันไก่ 50 เมื่อวาน');
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final entry in sizes.entries) {
    testWidgets('dashboard skeleton fits on ${entry.key}', (tester) async {
      tester.view.physicalSize = entry.value;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
          const MaterialApp(home: Scaffold(body: DashboardSkeletonBody())));
      await tester.pump(const Duration(milliseconds: 1200));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('skeleton holds still when the system removes animations',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Scaffold(body: DashboardSkeletonBody()),
      ),
    ));
    // With animations off nothing keeps scheduling frames.
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
