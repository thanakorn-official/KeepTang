import 'package:keeptang/services/slips/slip_import_planner.dart';
import 'package:keeptang/services/slips/slip_ocr_parser.dart';
import 'package:keeptang/services/slips/slip_party_extractor.dart';
import 'package:flutter_test/flutter_test.dart';

/// Text transcribed from the sample slips in assets/slip (one layout per
/// app and slip type). Each case lists what must be read from it.
class _Case {
  const _Case(
    this.name,
    this.text, {
    required this.amount,
    required this.at,
    required this.reference,
    required this.issuer,
    this.sender,
    this.recipient,
  });
  final String name;
  final String text;
  final double? amount;
  final DateTime? at;
  final String? reference;
  final String? issuer;
  final String? sender;
  final String? recipient;
}

final _cases = <_Case>[
  _Case(
    'K PLUS bill payment',
    '''
จ่ายบิลสำเร็จ
15 มี.ค. 68 01:00 น.
K+
นาย ธนากร ร
ธ.กสิกรไทย
xxx-x-x0597-x
เอ็มโอแอล เพย์เมนท์
002756560942
002756560942
เลขที่รายการ:
015074010033CPM13055
จำนวน:
77.50 บาท
ค่าธรรมเนียม:
0.00 บาท
สแกนตรวจสอบสลิป''',
    amount: 77.50,
    at: DateTime(2025, 3, 15, 1, 0),
    reference: '015074010033CPM13055',
    issuer: 'KBank',
    sender: 'ธนากร ร',
    recipient: 'เอ็มโอแอล เพย์เมนท์',
  ),
  _Case(
    'K PLUS transfer, reference before amount',
    '''
โอนเงินสำเร็จ
18 มิ.ย. 68 08:26 น.
K+
นาย ธนากร ร
ธ.กสิกรไทย
xxx-x-x0597-x
นาย ธนากร รื่นอายุ
ธ.กสิกรไทย
xxx-x-x9608-x
เลขที่รายการ:
015169082624BTF03550
จำนวน:
45.00 บาท
ค่าธรรมเนียม:
0.00 บาท''',
    amount: 45,
    at: DateTime(2025, 6, 18, 8, 26),
    reference: '015169082624BTF03550',
    issuer: 'KBank',
    sender: 'ธนากร ร',
    recipient: 'ธนากร รื่นอายุ',
  ),
  _Case(
    'K PLUS wallet top-up',
    '''
เติมเงินสำเร็จ
14 ส.ค. 68 23:33 น.
K+
นาย ธนากร ร
ธ.กสิกรไทย
xxx-x-x0597-x
TrueMoney Wallet
0650154701
เลขที่รายการ:
015226233305BPM04999
จำนวน:
100.00 บาท
ค่าธรรมเนียม:
0.00 บาท''',
    amount: 100,
    at: DateTime(2025, 8, 14, 23, 33),
    reference: '015226233305BPM04999',
    issuer: 'KBank',
  ),
  _Case(
    'MAKE by KBank transfer',
    '''
โอนเงินสำเร็จ
16 ก.ค. 2568 08:25
make
by KBank
ธนากร ร
xxx-x-x9608-x
จิรภิญญา วุฒิ
สมบูรณ์
xxx-x-x9711-x
จำนวน
100.00 บาท
ค่าธรรมเนียม
0.00 บาท
สแกนเพื่อตรวจสอบ
เลขที่รายการ: 0451975o6369c9d34jJt''',
    amount: 100,
    at: DateTime(2025, 7, 16, 8, 25),
    reference: '0451975o6369c9d34jJt',
    issuer: 'KBank',
  ),
  _Case(
    'MAKE by KBank merchant payment with shop and transaction codes',
    '''
ชำระเงินสำเร็จ
19 ธ.ค. 2568 16:44
make
by KBank
ธนากร ร
xxx-x-x9608-x
CJ 1586 คลองพยอม
ซ.22
xxx-x-xxxxxx3150-x
จำนวน
68.00 บาท
ค่าธรรมเนียม
0.00 บาท
สแกนเพื่อตรวจสอบ
เลขที่รายการ: 0453535o6ho37ijjSPB7
รหัสร้านค้า: KB000002066761
รหัสธุรกรรม: APIC17661374471046JF''',
    amount: 68,
    at: DateTime(2025, 12, 19, 16, 44),
    reference: '0453535o6ho37ijjSPB7',
    issuer: 'KBank',
  ),
  _Case(
    'Krungthai NEXT transfer',
    '''
Krungthai
กรุงไทย
โอนเงินสำเร็จ
รหัสอ้างอิง A25f1682b94064ba1
จาก
ธนากร ร * * *
กรุงไทย
XXX-X-XX650-4
ไปยัง
นาย ธนากร รื่นอายุ
พร้อมเพย์
XXX-XXXXXXXX-5336
จำนวนเงิน 100.00 บาท
ค่าธรรมเนียม 0.00 บาท
วันที่ทำรายการ 28 ส.ค. 2569 - 19:39''',
    amount: 100,
    at: DateTime(2026, 8, 28, 19, 39),
    reference: 'A25f1682b94064ba1',
    issuer: 'Krungthai',
    recipient: 'ธนากร รื่นอายุ',
  ),
  _Case(
    'Krungthai NEXT bill with reference 1 and 2',
    '''
Krungthai
กรุงไทย
จ่ายบิลสำเร็จ
รหัสอ้างอิง 2026020576989234
ธนากร ร***
กรุงไทย
XXX-X-XX650-4
REGISTRATION SIAM BUSINESS
(099400017495111)
เลขที่อ้างอิง 1 22565
เลขที่อ้างอิง 2 02010
จำนวนเงิน 3,000.00 บาท
ค่าธรรมเนียม 0.00 บาท
วันที่ทำรายการ 05 ก.พ. 2569 - 14:06''',
    amount: 3000,
    at: DateTime(2026, 2, 5, 14, 6),
    reference: '2026020576989234',
    issuer: 'Krungthai',
  ),
  _Case(
    'Krungthai NEXT top-up to Rabbit card',
    '''
Krungthai
กรุงไทย
จ่ายบิลสำเร็จ
รหัสอ้างอิง 20260302119365334
ธนากร ร***
กรุงไทย
XXX-X-XX650-4
บริษัท บางกอก สมาร์ทการ์ด ซิสเทม จำกัด
(24262)
หมายเลขอ้างอิง 0000202603021011902
หมายเลขแรบบิทการ์ด 160010002445430
จำนวนเงิน 100.00 บาท
ค่าธรรมเนียม 0.00 บาท
วันที่ทำรายการ 02 มี.ค. 2569 - 10:19''',
    amount: 100,
    at: DateTime(2026, 3, 2, 10, 19),
    reference: '20260302119365334',
    issuer: 'Krungthai',
  ),
  _Case(
    'PaoTang Pay wallet transfer, whole baht',
    '''
ทำรายการสำเร็จ
06 ต.ค. 69 07:29
Paotang
Pay
ธนากร ร***
G Wallet: *** ******** 2488
ธนากร รื่นอายุ
เป๋าตังเปย์: *** ******** 9690
จำนวนเงิน 8 บาท
ค่าธรรมเนียม 0 บาท
รหัสอ้างอิง 04538524886784926986''',
    amount: 8,
    at: DateTime(2026, 10, 6, 7, 29),
    reference: '04538524886784926986',
    issuer: 'PaoTang',
  ),
  _Case(
    'PaoTang co-payment: the paid amount, not the price',
    '''
ไทยช่วยไทย พลัส
60/40
เป๋าตัง
ทำรายการสำเร็จ
รหัสอ้างอิง ddd0148b41104393b397f6138aa28457
1 มิ.ย. 2569 22:59 น.
ธนากร ร***
G-Wallet ID: **** ******* 2488
บรรจง รื่นอายุ
อาหาร ของหวาน เครื่องดื่ม
ค่าสินค้า/บริการ 192 บาท
สิทธิไทยช่วยไทยพลัส -115.20 บาท
จำนวนเงินที่ชำระ 76.80 บาท''',
    amount: 76.80,
    at: DateTime(2026, 6, 1, 22, 59),
    reference: 'ddd0148b41104393b397f6138aa28457',
    issuer: 'PaoTang',
  ),
  _Case(
    'PaoTang QR payment',
    '''
เป๋าตัง
ทำรายการสำเร็จ
03 ส.ค. 69 23:08
ธนากร ร***
G Wallet: *** ******** 2488
นาย ธนากร รื่นอายุ
เลขพร้อมเพย์: *** ******** 5336
จำนวนเงิน 17.40 บาท
ค่าธรรมเนียม 0 บาท
รหัสอ้างอิง E30e332c5558b4720''',
    amount: 17.40,
    at: DateTime(2026, 8, 3, 23, 8),
    reference: 'E30e332c5558b4720',
    issuer: 'PaoTang',
  ),
  _Case(
    'Dime! transfer',
    '''
โอนเงิน
2.97 บาท
ค่าธรรมเนียม 0.00 บาท
จาก
นาย ธนากร รื่นอายุ
x-5758
ไปยัง
นาย ธนากร รื่นอายุ
x-5336
สแกนเพื่อ
ตรวจสอบสลิป
วันที่ 14 ส.ค. 2569 - 07:37 น.
เลขที่สลิป 622607739826
Dime!
โดย ธ. เกียรตินาคินภัทร''',
    amount: 2.97,
    at: DateTime(2026, 8, 14, 7, 37),
    reference: '622607739826',
    issuer: 'Dime',
    sender: 'ธนากร รื่นอายุ',
    recipient: 'ธนากร รื่นอายุ',
  ),
  _Case(
    'Dime! US stock order paid in baht',
    '''
สถานะ (ณ 20 ก.ค. 69 - 03:48 น.)
รอดำเนินการ
คุณส่งคำสั่งซื้อหุ้นด้วยเงินบาทเรียบร้อยแล้ว
ซื้อ VOO
NYSE Arca
49.92 THB
ใช้ราคาตลาด (Market)
มูลค่าหุ้น 49.58 THB
ค่าคอมมิชชัน 0.32 THB
ภาษีมูลค่าเพิ่ม 7% (VAT) 0.02 THB
อัตราแลกเปลี่ยน 1 USD = 33.73 THB
จำนวนเงิน (USD) 1.48 USD
ประเภทคำสั่ง ราคาตลาด (Market)
วันที่ส่งคำสั่ง Dime! Fast
20 ก.ค. 69 - 03:48 น.
บัญชีชำระเงิน Dime! Save
นาย ธนากร รื่นอายุ
209-299575-8
เลขที่บัญชีหลักทรัพย์ต่างประเทศ 80002170847
เลขที่คำสั่ง STKBML2026071908484
6033295
รายละเอียดการโอน
วันที่ชำระเงิน 20 ก.ค. 69
เลขที่อ้างอิงการชำระเงิน 01KXTJA3SD3ZZ7HGW7 A07V0C5X
บัญชีรับเงิน Dime! USD''',
    amount: 49.92,
    at: DateTime(2026, 7, 20, 3, 48),
    reference: 'STKBML20260719084846033295',
    issuer: 'Dime',
  ),
  _Case(
    'Rabbit wallet top-up via K PLUS',
    '''
เติมเงินผ่าน K PLUS
ประเภทรายการ เติมเงิน
วันเวลาที่ทำรายการ 03/08/25 | 12:27:38
วอลเล็ทไอดี 160010002445430
ช่องทาง K PLUS
หมายเลขรายการ 25949313
หมายเลขอ้างอิง 0000202508031003558
ยอดเงิน ฿ 100.00
ยอดรวม 100.00 บาท''',
    amount: 100,
    at: DateTime(2025, 8, 3, 12, 27),
    reference: '0000202508031003558',
    issuer: 'Rabbit',
  ),
  _Case(
    'TrueMoney to PromptPay',
    '''
truemoney
฿ 15.17
ธนากร รื่น****
บัญชีทรูมันนี่ ***-***-4701
จากวอลเล็ท
นาย ธนากร รื่น****
004-*********-336
พร้อมเพย์
วันที่ทำรายการ 3 ส.ค. 2569 23:07:42
เลขที่อ้างอิง 50056871050562
สถานที่ทำรายการ Krung Thep Maha Nakhon,
ประเทศไทย
สแกนคิวอาร์โค้ดนี้
เพื่อตรวจสอบรายการ''',
    amount: 15.17,
    at: DateTime(2026, 8, 3, 23, 7),
    reference: '50056871050562',
    issuer: 'TrueMoney',
  ),
  _Case(
    'TrueMoney wallet to wallet',
    '''
truemoney
฿ 0.10
ธนากร รื่น****
บัญชีทรูมันนี่ 06*-***-4701
จากวอลเล็ท
จิรภิญญา วุฒิสมบูรณ์
บัญชีทรูมันนี่ 06*-***-7658
วันที่ทำรายการ 08 ธ.ค. 2568 16:47:40
หมายเลขการทำรายการ 50048642906749
สแกนคิวอาร์โค้ดนี้ด้วยแอปทรูมันนี่
เพื่อตรวจสอบรายการ
สถานที่ทำรายการ Krung Thep Maha Nakhon,
ประเทศไทย''',
    amount: 0.10,
    at: DateTime(2025, 12, 8, 16, 47),
    reference: '50048642906749',
    issuer: 'TrueMoney',
  ),
];

DateTime _minute(DateTime d) =>
    DateTime(d.year, d.month, d.day, d.hour, d.minute);

void main() {
  _registerPaoTangGarbled();
  for (final c in _cases) {
    group(c.name, () {
      final ocr = SlipOcrParser.parse(c.text);
      final parties = SlipPartyExtractor.extract(c.text);
      test('amount', () => expect(ocr.amount, c.amount));
      test('date and time', () {
        expect(ocr.date == null ? null : _minute(ocr.date!), c.at);
        expect(ocr.hasTime, c.at != null);
      });
      test('reference', () => expect(ocr.referenceNumber, c.reference));
      test('issuer', () => expect(parties.issuerBank, c.issuer));
      if (c.sender != null) {
        test('sender', () => expect(parties.sender, c.sender));
      }
      if (c.recipient != null) {
        test('recipient', () => expect(parties.recipient, c.recipient));
      }
      test('is recognised as a slip', () {
        final plan = SlipImportPlanner.plan(
          ocr: ocr,
          rawText: c.text,
          accounts: const [],
          existing: const [],
          fallbackAt: DateTime(2000),
        );
        expect(plan.status, isNot(SlipStatus.notSlip));
        expect(plan.amountSatang, (c.amount! * 100).round());
      });
    });
  }

  // The same slips as Tesseract tends to return them: "ำ" split into
  // nikhahit + sara aa, labels split by stray spaces, colons dropped.
  String noisy(String text) => text
      .replaceAll('ำ', 'ํา')
      .replaceAll('จำนวน', 'จ ํา นวน')
      .replaceAll('อ้างอิง', 'อ้าง อิง')
      .replaceAll('รายการ', 'ราย การ')
      .replaceAll(RegExp(r':(?=\s|$)', multiLine: true), '');
  for (final c in _cases) {
    test('${c.name} survives OCR noise', () {
      final text = noisy(c.text);
      final ocr = SlipOcrParser.parse(text);
      expect(ocr.amount, c.amount, reason: 'amount');
      expect(ocr.date == null ? null : _minute(ocr.date!), c.at,
          reason: 'date');
      expect(ocr.referenceNumber, c.reference, reason: 'reference');
      expect(SlipPartyExtractor.extract(text).issuerBank, c.issuer,
          reason: 'issuer');
    });
  }

  test('an account-opening notice is not a payment slip', () {
    const text = '''
Krungthai
กรุงไทย
เปิดบัญชีออนไลน์สำเร็จ
รหัสอ้างอิง
c626bf0d-17d6-422c-a5c2-a4f2d6b63269
ธนากร รื่นอายุ
NEXT Savings
XXX-X-XX650-4
สาขาผู้ดูแลบัญชี สาขาตลาดวังน้อย
จำนวนเงินเปิดบัญชี 0.00 บาท
วันที่เปิดบัญชี 21 พ.ย. 2568 - 16:43
อีเมล t*********1@gmail.com
เบอร์มือถือ XXX XXX 4701''';
    final ocr = SlipOcrParser.parse(text);
    final plan = SlipImportPlanner.plan(
      ocr: ocr,
      rawText: text,
      accounts: const [],
      existing: const [],
      fallbackAt: DateTime(2000),
    );
    expect(plan.status, SlipStatus.notSlip);
  });
}

// Real Tesseract output of a PaoTang slip whose app name is unreadable: the
// bank must still be recognised from the G-Wallet line.
void _registerPaoTangGarbled() {
  test('PaoTang slip with a garbled app name is still attributed', () {
    const text = '''
sh War
‘= 66/40           เบาตง
@ กํารายการสําเร็จ
รหัสอ้างอิง dddO148b41104393b397f6138aa28457
1 มิ.ย. 2569 22:59 น.
ic    ธนากร s***
G-Wallet ID: **** ******* 2488
Ww    บรรจง รีนอายุ
ค่าสินค้า/บริการ              192 บาท
จํานวนเงินที่ชําระ           76.80 บาท''';
    expect(SlipPartyExtractor.extract(text).issuerBank, 'PaoTang');
    final ocr = SlipOcrParser.parse(text);
    expect(ocr.amount, 76.80);
    expect(ocr.date, DateTime(2026, 6, 1, 22, 59));
  });
}
