import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/models/payment_account.dart';
import 'package:keeptang/services/slips/slip_import_planner.dart';
import 'package:keeptang/services/slips/slip_ocr_parser.dart';
import 'package:keeptang/services/slips/slip_party_extractor.dart';
import 'package:keeptang/services/slips/slip_qr.dart';

String _tlv(String tag, String value) =>
    '$tag${value.length.toString().padLeft(2, '0')}$value';

/// A slip verification payload with a correct checksum (made-up reference).
String _slipPayload(String bank, String ref, {String country = 'TH'}) {
  final inner = _tlv('00', '000001') + _tlv('01', bank) + _tlv('02', ref);
  final body = '${_tlv('00', inner)}${_tlv('51', country)}9104';
  return body + SlipQr.crc16(body);
}

String _p2pPayload(String id) {
  final inner = _tlv('00', '01') +
      _tlv('01', '01') +
      _tlv('02', 'P2P') +
      _tlv('03', id) +
      _tlv('04', '12345678');
  final body = '${_tlv('00', inner)}9104';
  return body + SlipQr.crc16(body);
}

void main() {
  group('SlipQr.parse', () {
    test('reads the bank code and reference of a slip code', () {
      final qr = SlipQr.parse(_slipPayload('004', '016123456789ABC01234'))!;
      expect(qr.bankCode, '004');
      expect(qr.bank, 'KBank');
      expect(qr.reference, '016123456789ABC01234');
    });

    test('names the banks of the sample apps', () {
      expect(SlipQr.parse(_slipPayload('006', 'C2025112116431234'))!.bank,
          'Krungthai');
      expect(SlipQr.parse(_slipPayload('069', 'DM2608140037110001abcd'))!.bank,
          'KKP');
      expect(
          SlipQr.parse(_slipPayload('014', '2025112116431234'))!.bank, 'SCB');
    });

    test('reads the TrueMoney wallet-to-wallet variant', () {
      final qr = SlipQr.parse(_p2pPayload('12345678901234'))!;
      expect(qr.trueMoneyP2P, isTrue);
      expect(qr.bank, 'TrueMoney');
      expect(qr.reference, '12345678901234');
    });

    test('refuses a code whose checksum does not match', () {
      final good = _slipPayload('004', '016123456789ABC01234');
      final tampered = good.replaceFirst('ABC', 'ABD');
      expect(SlipQr.parse(tampered), isNull);
    });

    test('refuses QR codes that are not slips', () {
      // A PromptPay "pay me" code: valid EMVCo with a CRC, but no slip tag.
      final body = '${_tlv('00', '01')}${_tlv('01', '11')}'
          '${_tlv('29', _tlv('00', 'A000000677010111') + _tlv('01', '0066812345678'))}'
          '${_tlv('53', '764')}${_tlv('58', 'TH')}9104';
      expect(SlipQr.parse(body + SlipQr.crc16(body)), isNull);
      expect(SlipQr.parse('https://example.com/x'), isNull);
      expect(SlipQr.parse(''), isNull);
      expect(SlipQr.parse(null), isNull);
      expect(SlipQr.parse(_slipPayload('004', 'X', country: 'TH')), isNull);
      expect(
          SlipQr.parse(
              _slipPayload('004', '016123456789ABC01234', country: 'US')),
          isNull);
    });

    test('firstOf skips other codes', () {
      final qr = SlipQr.firstOf([
        'https://example.com',
        null,
        _slipPayload('006', 'A27abc123456789')
      ]);
      expect(qr?.bank, 'Krungthai');
    });
  });

  group('SlipQr.resolveIssuer', () {
    final kbank = SlipQr.parse(_slipPayload('004', '016123456789ABC01234'));
    final ktb = SlipQr.parse(_slipPayload('006', 'C2025112116431234'));
    final kkp = SlipQr.parse(_slipPayload('069', 'DM2608140037110001abcd'));
    final bay = SlipQr.parse(_slipPayload('025', 'APF123456789012345abcdefg'));

    test('the code wins over a text or logo reading that disagrees', () {
      expect(SlipQr.resolveIssuer(kbank, textIssuer: 'Krungthai'), 'KBank');
      expect(SlipQr.resolveIssuer(ktb, logoBank: 'KBank'), 'Krungthai');
    });

    test('an app that carries its bank\'s code keeps its own name', () {
      expect(SlipQr.resolveIssuer(ktb, textIssuer: 'PaoTang'), 'PaoTang');
      expect(SlipQr.resolveIssuer(kkp, textIssuer: 'Dime'), 'Dime');
      expect(SlipQr.resolveIssuer(bay, logoBank: 'TrueMoney'), 'TrueMoney');
    });

    test('the code names the bank when nothing else does', () {
      expect(SlipQr.resolveIssuer(ktb), 'Krungthai');
      expect(SlipQr.resolveIssuer(kkp), 'KKP');
    });

    test('without a code the old order applies', () {
      expect(SlipQr.resolveIssuer(null, textIssuer: 'SCB', logoBank: 'KBank'),
          'SCB');
      expect(SlipQr.resolveIssuer(null, logoBank: 'KBank'), 'KBank');
    });
  });

  group('SlipQr.applyTo', () {
    test('marks the image as a slip and fills a missing reference', () {
      final qr = SlipQr.parse(_slipPayload('006', 'C2025112116431234'))!;
      final r = qr.applyTo(const SlipOcrResult(amount: 50));
      expect(r.looksLikeTransferSlip, isTrue);
      expect(r.referenceNumber, 'C2025112116431234');
      expect(r.amount, 50);
    });

    test('replaces a misread KBank reference with the exact one', () {
      final qr = SlipQr.parse(_slipPayload('004', '0451975o6369c9d34jJt'))!;
      final r = qr.applyTo(const SlipOcrResult(
          transactionNumber: '0451975o6369c9d34jJl', referenceConfidence: 4));
      expect(r.referenceNumber, '0451975o6369c9d34jJt');
    });

    test('keeps a readable reference for banks not checked against print', () {
      final qr = SlipQr.parse(_slipPayload('006', 'C2025112116431234'))!;
      final r = qr.applyTo(const SlipOcrResult(
          transactionNumber: '202511211643123456', referenceConfidence: 4));
      expect(r.referenceNumber, '202511211643123456');
    });
  });

  group('screenshots of slips', () {
    const kplus = '''โอนเงินสำเร็จ
18 มิ.ย. 68 08:26 น.
K+
นาย ทดสอบ ก
ธ.กสิกรไทย
xxx-x-x1111-x
นาย ทดสอบ ข
ธ.กสิกรไทย
xxx-x-x2222-x
เลขที่รายการ:
015169082624BTF03550
จำนวน:
45.00 บาท''';

    for (final bar in [
      '10:22 ⏰ 📶 4G 87%',
      '9:41\nLTE 53%',
      '23:15 💬 M ◀ •\n86%',
    ]) {
      test('status bar "${bar.split('\n').first}" does not hide the bank', () {
        expect(SlipPartyExtractor.detectIssuer('$bar\n$kplus\n◀ ● ■'), 'KBank');
      });
    }

    test('status bar lines are recognised, slip lines are not', () {
      expect(SlipPartyExtractor.isPhoneChrome('10:22 ⏰ 📶 4G 87%'), isTrue);
      expect(SlipPartyExtractor.isPhoneChrome('LTE 53%'), isTrue);
      expect(SlipPartyExtractor.isPhoneChrome('◀ ● ■'), isTrue);
      expect(SlipPartyExtractor.isPhoneChrome('ธ.กสิกรไทย'), isFalse);
      expect(SlipPartyExtractor.isPhoneChrome('โอนเงินสำเร็จ'), isFalse);
      expect(SlipPartyExtractor.isPhoneChrome('Krungthai'), isFalse);
      expect(SlipPartyExtractor.isPhoneChrome('45.00 บาท'), isFalse);
    });

    test('a screenshot whose text reads poorly is still a slip with a QR code',
        () {
      final qr = SlipQr.parse(_slipPayload('006', 'C2025112116431234'))!;
      const ocr = SlipOcrResult(amount: 120);
      final plan = SlipImportPlanner.plan(
        ocr: qr.applyTo(ocr),
        rawText: '10:22 4G 87%\n120.00',
        accounts: const <PaymentAccount>[],
        existing: const [],
        fallbackAt: DateTime(2026, 12, 11),
        qr: qr,
      );
      expect(plan.status, isNot(SlipStatus.notSlip));
      expect(plan.issuerBank, 'Krungthai');
      expect(plan.referenceNumber, 'C2025112116431234');
      // The same image without its code is not taken for a slip.
      final without = SlipImportPlanner.plan(
        ocr: ocr,
        rawText: '10:22 4G 87%\n120.00',
        accounts: const <PaymentAccount>[],
        existing: const [],
        fallbackAt: DateTime(2026, 12, 11),
      );
      expect(without.status, SlipStatus.notSlip);
    });
  });
}
