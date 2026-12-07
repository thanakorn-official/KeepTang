import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/models/transaction_model.dart';

void main() {
  final now = DateTime(2026, 12, 7, 15, 30);

  test('a day after today is a forward entry', () {
    expect(
        TransactionModel.isFutureDay(DateTime(2026, 12, 8), now: now), isTrue);
    expect(TransactionModel.isFutureDay(DateTime(2027, 1, 1, 0, 1), now: now),
        isTrue);
  });

  test('today (even a later time) and the past are normal entries', () {
    expect(
        TransactionModel.isFutureDay(DateTime(2026, 12, 7, 23, 59), now: now),
        isFalse);
    expect(
        TransactionModel.isFutureDay(DateTime(2026, 12, 7), now: now), isFalse);
    expect(
        TransactionModel.isFutureDay(DateTime(2025, 1, 1), now: now), isFalse);
  });
}
