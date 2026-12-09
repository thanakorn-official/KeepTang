import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/widgets/balance_input_box.dart';

void main() {
  test('amounts read out in Thai words', () {
    expect(thaiBahtText(0), 'ศูนย์บาทถ้วน');
    expect(thaiBahtText(500000), 'ห้าพันบาทถ้วน');
    expect(thaiBahtText(2400000), 'สองหมื่นสี่พันบาทถ้วน');
    expect(thaiBahtText(102150), 'หนึ่งพันยี่สิบเอ็ดบาทห้าสิบสตางค์');
    expect(thaiBahtText(1100), 'สิบเอ็ดบาทถ้วน');
    expect(thaiBahtText(100), 'หนึ่งบาทถ้วน');
    expect(thaiBahtText(100000100), 'หนึ่งล้านเอ็ดบาทถ้วน');
    expect(thaiBahtText(-5000), 'ลบห้าสิบบาทถ้วน');
    expect(thaiBahtText(25), 'ยี่สิบห้าสตางค์');
  });

  test('typing groups thousands and keeps two decimals at most', () {
    final f = GroupedAmountFormatter();
    String type(String old, String next) => f
        .formatEditUpdate(
            TextEditingValue(text: old), TextEditingValue(text: next))
        .text;
    expect(type('', '5000'), '5,000');
    expect(type('5,000', '5,0000'), '50,000');
    expect(type('50', '50.5'), '50.5');
    expect(type('50.55', '50.555'), '50.55');
    expect(type('', '007'), '7');
    expect(type('', 'abc'), '');
    expect(type('', '-5'), '');
    expect(GroupedAmountFormatter(allowNegative: true)
        .formatEditUpdate(const TextEditingValue(text: ''),
            const TextEditingValue(text: '-1200'))
        .text, '-1,200');
  });
}
