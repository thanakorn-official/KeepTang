import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/services/payment_chart_data.dart';

void main() {
  final styles = PaymentStyles(
    {
      'KBank': Icons.account_balance_rounded,
      'Cash': Icons.payments_rounded,
      'Wallet': Icons.wallet_rounded,
      PaymentStyles.unspecified: Icons.help_outline_rounded,
    },
    {
      'KBank': Colors.green,
      'Cash': Colors.orange,
      'Wallet': Colors.blue,
      PaymentStyles.unspecified: Colors.blueGrey,
    },
  );

  Map<String, dynamic> tx(String pay, num amount, bool expense,
          {Map<String, dynamic> extra = const {}}) =>
      {
        'paymentMethod': pay,
        'amount': amount,
        'isExpense': expense ? 1 : 0,
        ...extra
      };

  test('every account at its balance, in the order the user arranged', () {
    // Newest first: Wallet is seen before KBank, but KBank is arranged first.
    final slices = mainChartSlices([
      tx('Wallet', 40, false),
      tx('KBank', 100, false),
      tx('KBank', 30, true),
      tx('Cash', 25, true),
    ], styles);
    expect(slices.map((s) => s.name), ['KBank', 'Cash', 'Wallet']);
    expect(slices[0].signed, 70);
    expect(slices[1].signed, -25);
    expect(slices[1].value, 25); // a negative balance is drawn at its size
    expect(slices[0].color, Colors.green);
  });

  test('hidden, deleted, empty and unknown accounts', () {
    final slices = mainChartSlices([
      tx('KBank', 100, false, extra: {'hiddenFromDashboard': true}),
      tx('KBank', 50, false, extra: {'deletedAt': '2026-01-01'}),
      tx('Cash', 10, false),
      tx('Cash', 10, true), // nets to zero: left out
      tx('Old name', 5, true),
    ], styles);
    expect(slices.map((s) => s.name), ['Old name']);
    // A name that is not one of the user's accounts is red with a "?".
    expect(slices.single.color, Colors.red);
    expect(slices.single.icon, Icons.help_outline_rounded);
  });
}
