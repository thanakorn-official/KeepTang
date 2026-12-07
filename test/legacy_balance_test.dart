import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/services/payment_account_store.dart';

void main() {
  test('an old account starts with the balance its transactions already had',
      () {
    final docs = <Map<String, dynamic>>[
      {'paymentMethod': 'Make', 'amount': 1000.0, 'isExpense': 0},
      {'paymentMethod': 'Make', 'amount': 250.5, 'isExpense': 1},
      {'paymentMethod': 'Make', 'amount': 0.1, 'isExpense': true},
      {'paymentMethod': 'Cash', 'amount': 40, 'isExpense': 1},
      {'paymentMethod': 'Other', 'amount': 999, 'isExpense': 0},
      {'paymentMethod': 'Make', 'amount': 'bad', 'isExpense': 0},
      {'amount': 5, 'isExpense': 0},
    ];
    final r = PaymentAccountStore.balancesFromTransactions(
        docs, {'Make', 'Cash', 'Unused'});
    expect(r['Make'], 74940); // 1000.00 - 250.50 - 0.10
    expect(r['Cash'], -4000);
    expect(r['Unused'], 0);
    expect(r.containsKey('Other'), isFalse);
  });
}
