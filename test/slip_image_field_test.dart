import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/models/transaction_model.dart';

void main() {
  Map<String, dynamic> doc([Map<String, dynamic> extra = const {}]) => {
        'id': 'a',
        'title': 'x',
        'amount': 10,
        'date': '2026-03-02T10:00:00.000',
        'isExpense': 1,
        'category': 'ไม่ระบุ',
        ...extra,
      };

  test('a transaction remembers the slip it came from', () {
    final tx = TransactionModel.fromMap(doc({'slipImage': '123_45.jpg'}));
    expect(tx.slipImage, '123_45.jpg');
    expect(tx.toMap()['slipImage'], '123_45.jpg');
  });

  test('older transactions have no slip and write no empty field', () {
    final tx = TransactionModel.fromMap(doc());
    expect(tx.slipImage, isEmpty);
    expect(tx.toMap().containsKey('slipImage'), isFalse);
  });
}
