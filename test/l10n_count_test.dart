import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/main.dart' show languageNotifier;
import 'package:keeptang/utils/l10n.dart';

void main() {
  tearDown(() => languageNotifier.value = 'th');

  test('English says "1 entry" and "2 entries"', () {
    languageNotifier.value = 'en';
    expect(T.count('slipSaveN', 1), 'Save 1 entry');
    expect(T.count('slipSaveN', 2), 'Save 2 entries');
    expect(T.count('nEntries', 1), '1 entry');
    expect(T.count('nEntries', 0), '0 entries');
  });

  test('Thai has one form for every number', () {
    languageNotifier.value = 'th';
    expect(T.count('slipSaveN', 1), 'บันทึก 1 รายการ');
    expect(T.count('slipSaveN', 3), 'บันทึก 3 รายการ');
  });

  test('a text without a singular form still fills in the number', () {
    languageNotifier.value = 'en';
    expect(T.count('slipMinutes', 1), '1 min');
  });
}
