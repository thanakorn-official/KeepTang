import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/services/slips/slip_ocr_parser.dart';

void main() {
  test('reads a split English label and reference with OCR spacing', () {
    final result = SlipOcrParser.parse('''
Bank transfer receipt
Amount THB 360.00
Transaction
Reference No. : TXN ‐ ００１２
３４５６
Date: 2026-11-21
''');
    expect(result.referenceNumber, 'TXN-00123456');
    expect(result.looksLikeTransferSlip, isTrue);
  });

  test('reads a reference after a spaced Thai transfer label', () {
    final result = SlipOcrParser.parse('''
โอนเงินสำเร็จ
จำนวนเงิน 70.50 บาท
หมาย เลข อ้าง อิง การ โอน
๐๐๑๒ ๓๔๕๖ ๗๘๙๐
''');
    expect(result.referenceNumber, '001234567890');
    expect(result.amount, 70.50);
  });

  test('reads the Thai reference code label before inline Thai digits', () {
    final result = SlipOcrParser.parse('รหัสอ้างอิงที่： ๐๐๑๒๓๔๕๖๗๘');
    expect(result.referenceNumber, '0012345678');
    expect(result.looksLikeTransferSlip, isFalse);
  });

  test('reads the Thai reference after a separated clock on the same line', () {
    final result =
        SlipOcrParser.parse('เวลา 14:24 น. | รหัสอ้างอิง: TH-00123456');
    expect(result.referenceNumber, 'TH-00123456');
  });

  test('rejoins Thai reference label syllables split over three OCR lines', () {
    final result = SlipOcrParser.parse('''
โอนเงินสำเร็จ
ยอดเงิน 80.00 บาท
ร หั ส
อ้ า ง
อิ ง : KT-００１２３４５６
''');
    expect(result.referenceNumber, 'KT-00123456');
    expect(result.looksLikeTransferSlip, isTrue);
  });

  test('prefers a qualified Thai transaction reference to a generic one', () {
    for (final label in [
      'รหัสอ้างอิงของรายการโอนเงิน',
      'รหัสอ้างอิงธุรกรรม',
    ]) {
      final result = SlipOcrParser.parse('''
รหัสอ้างอิง: GEN-00123456
$label
BANK-00123456
''');
      expect(result.referenceNumber, 'BANK-00123456', reason: label);
    }
  });

  test('recognizes words split inside an English reference label', () {
    final result = SlipOcrParser.parse('''
Trans action
Ref er ence N o. : ENG-00123456
''');
    expect(result.referenceNumber, 'ENG-00123456');
  });

  test('recognizes RRN labels without losing a reference prefix', () {
    expect(
      SlipOcrParser.parse('RRN: 001234567890').referenceNumber,
      '001234567890',
    );
    expect(
      SlipOcrParser.parse('Reference No.: RRN-001234567890').referenceNumber,
      'RRN-001234567890',
    );
  });

  test('prefers the bank transaction ID to order and numbered references', () {
    final result = SlipOcrParser.parse('''
Order Reference: ORDER-123456
Ref. 1: 123456789012345
Reference: GENERIC-112233
Transfer ID: BANK-000456789; Fee 0.00
''');
    expect(result.referenceNumber, 'BANK-000456789');
  });

  test('keeps a short complete reference separate from the next account', () {
    final result = SlipOcrParser.parse('''
Ref. No.: A1B2C3
1234567890
''');
    expect(result.referenceNumber, 'A1B2C3');
  });

  test('keeps a complete code separate from an ambiguous numeric next line',
      () {
    final result = SlipOcrParser.parse('Ref No.: A1B2C3\n5000');
    expect(result.referenceNumber, 'A1B2C3');
  });

  test('does not infer references from dates or unrelated field values', () {
    final values = [
      'Date: 2026-11-21',
      '21 November 2026',
      '21 / 11 / 2026',
      'Account: 1234567890',
      '123-4-56789-0',
      'XXX-X-12345-X',
      '1-2345-67890-12-3',
      'Fee: 123456.50',
    ];
    for (final value in values) {
      final result = SlipOcrParser.parse('Reference number:\n$value');
      expect(result.referenceNumber, isNull, reason: value);
    }
  });

  test('long account or tax IDs after a field label are not fallback refs', () {
    final result = SlipOcrParser.parse('''
Transfer successful
Amount THB 100.00
21/11/2026
Account ID
ABC0011223344556677
Tax ID
999901234567890123
''');
    expect(result.referenceNumber, isNull);
  });

  test('a grouped standalone code can be used with bank transfer context', () {
    const code = '00012 34567 890123';
    final result = SlipOcrParser.parse('''
Transfer successful
Amount THB 100.00
Date: 21/11/2026
$code
''');
    expect(result.referenceNumber, '0001234567890123');
    expect(SlipOcrParser.parse(code).referenceNumber, isNull);
  });

  test('K PLUS code: letter O read in a digit group becomes 0', () {
    expect(SlipOcrParser.repairBankCode('016144103412CTFO1514'),
        '016144103412CTF01514');
    expect(SlipOcrParser.repairBankCode('O16144103412CTF01514'),
        '016144103412CTF01514');
    // Other shapes are never touched.
    expect(SlipOcrParser.repairBankCode('ABC123'), 'ABC123');
    expect(SlipOcrParser.repairBankCode('015123021815BPM1423'),
        '015123021815BPM1423');
  });

  test('K PLUS top-up slip: 18-digit code under a noisy label (real OCR)', () {
    final result = SlipOcrParser.parse('''
เติมเงินสําเร็จ                  kX
3 4.A.68 11:23 U.                           +
นาย ธนากรร        Wa
ธ.กสิกรไทย      ์        =
XxXx-x-x0597-x     S   aati
บริษัท บางกอก สมาร์ทการ์ด ซิสเทม
0000202508030002686 ' | i
0884012875428      เห
เลขที่รายการ:   ร ล      1 41
2000 015215112341502918    [๒] Ba ie [๒]
งบ100.00 User sre  ae ;
''');
    expect(result.referenceNumber, '015215112341502918');
  });

  test('K PLUS transfer slip: O in the digit group is repaired (real OCR)', () {
    final result = SlipOcrParser.parse('''
โอนเงินสำเร็จ
21 พ.ย. 68 10:15 น.
จำนวน: 100.00 บาท
รหัสอ้างอิง:
016144103412CTFO1514
''');
    expect(result.referenceNumber, '016144103412CTF01514');
  });

  test('K PLUS code without a label is found by its own shape (real OCR)', () {
    final result = SlipOcrParser.parse('''
จ่ายบิลสําเร็จ
13:10 น.
ถุงเงิน (ครัวคุณก้อย)
5 = 016306131040APM05695 ตรวจสอบสลิป . “
''');
    expect(result.referenceNumber, '016306131040APM05695');
  });

  test('a labelled neighbour number does not beat a valid K PLUS code', () {
    final result = SlipOcrParser.parse('''
เติมเงินสําเร็จ
5 พ.ค. 68 12:47 น.
2025050302180190770
เลขที่รายการ:
015123021815BPM14235
''');
    expect(result.referenceNumber, '015123021815BPM14235');
  });

  test('a code whose date/time part is impossible is not accepted', () {
    // month/day 999, hour 77: not a K PLUS timestamp.
    final result = SlipOcrParser.parse('099999777777BPM05695 ตรวจสอบสลิป');
    expect(result.referenceNumber, isNull);
  });

  test('crop passes vote: two agreeing readings beat one misread', () {
    final good = SlipOcrParser.fromCodePasses([
      'เลขที่รายการ:\n016313 172929 BQR04793',
      '016313172929BQR04793',
      '0163131729298QR04793'.replaceFirst('8QR', 'BQ8'),
    ]);
    expect(good?.referenceNumber, '016313172929BQR04793');
    expect(good?.referenceConfidence, 6);
    expect(SlipOcrParser.fromCodePasses(['no code here']), isNull);
  });
}
