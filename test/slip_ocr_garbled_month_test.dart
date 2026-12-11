import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/services/slips/slip_import_planner.dart';
import 'package:keeptang/services/slips/slip_ocr_parser.dart';

/// OCR text as read on a Samsung A55 from December slips: the Thai month
/// "ธ.ค." comes out as "5.A.", "S.A." or "5.a.", sometimes glued to the day.
void main() {
  group('December read as 5.A. / S.A.', () {
    test('MAKE by KBank', () {
      final r = SlipOcrParser.parse('''
โอนเงินสําเร็จ                  make
11 5.A. 2569 09:55                                     by ไขิอณั
ทดสอบ หนึ่ง
XXX-x-x1111-x
300.00 un
ค่าธรรมเนียม
0.00 บาท''');
      expect(r.date, DateTime(2026, 12, 11, 9, 55));
      expect(r.hasTime, isTrue);
    });

    test('GSB with the day glued to the month', () {
      final r = SlipOcrParser.parse('''
รายการโอนเงินสําเร็จ
จํานวนเงิน
29,500.00
115.a.2569 09:25
ธนาคารออมสิน''');
      expect(r.date, DateTime(2026, 12, 11, 9, 25));
      expect(r.hasTime, isTrue);
    });

    test('PaoTang with a two-digit year', () {
      final r = SlipOcrParser.parse('''
ทํารายการสําเร็จ
02 S.A. 69 07:47
จํานวนเงิน                           32 บาท''');
      expect(r.date, DateTime(2026, 12, 2, 7, 47));
      expect(r.hasTime, isTrue);
    });

    test('only a day, the token and a year are repaired', () {
      expect(SlipOcrParser.repairGarbledMonth('9 S.A. 69 17:32'),
          startsWith('9 ธ.ค. 69'));
      expect(SlipOcrParser.repairGarbledMonth('USA 2025'), 'USA 2025');
      expect(
          SlipOcrParser.repairGarbledMonth('รุ่น 5.A. ใหม่'), 'รุ่น 5.A. ใหม่');
      expect(SlipOcrParser.repairGarbledMonth('B 15.50 2569'), 'B 15.50 2569');
    });
  });

  group('screens that list balances are not slips', () {
    const accounts = '''
Manage My Accounts
Press and hold a card, then drag to reorder
1 1 Banks- 4                            B 2,609.68
กสิกร
Bank - KBank
B 0.00
Balance as of 8 Dec 2026 01:24
Make
Bank - KBank
B 2,000.00''';
    const accountsTh = '''
จัดการบัญชีของฉัน
เงินสด
ยอดเดิมจากรายการ -B 802.51
กสิกร
ยอดเดิมจากรายการ B 0.00
Make
ยอดเดิมจากรายการ -B 4,640.00
กรุงไทย
ยอดเดิมจากรายการ B 455.68''';

    for (final (name, text) in [('English', accounts), ('Thai', accountsTh)]) {
      test('account list ($name)', () {
        final r = SlipOcrParser.parse(text);
        expect(r.looksLikeTransferSlip, isFalse);
        expect(r.hasSlipHint, isFalse);
        final plan = SlipImportPlanner.plan(
          ocr: r,
          rawText: text,
          accounts: const [],
          existing: const [],
          fallbackAt: DateTime(2026, 12, 8),
        );
        expect(plan.status, SlipStatus.notSlip);
      });
    }

    test('a slip that shows a balance as well is still a slip', () {
      final r = SlipOcrParser.parse('''
โอนเงินสำเร็จ
8 ธ.ค. 69 10:00
จำนวนเงิน ฿ 100.00
ค่าธรรมเนียม ฿ 0.00
ยอดเงินคงเหลือ ฿ 1,234.00
ธนาคารกสิกรไทย''');
      expect(r.looksLikeTransferSlip, isTrue);
      expect(r.amount, 100);
    });
  });
}
