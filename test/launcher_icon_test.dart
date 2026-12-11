import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The adaptive launcher icon carries its own black plate. With a
/// transparent background some launchers drew a plate and some none, so
/// the debug and release builds looked different on the same phone.
void main() {
  const res = 'android/app/src/main/res';

  test('the adaptive icon has a solid background layer', () {
    final xml =
        File('$res/mipmap-anydpi-v26/keeptang_receipt.xml').readAsStringSync();
    expect(xml, contains('@color/ic_launcher_background'));
    expect(xml, isNot(contains('transparent')));
  });

  test('that background is black', () {
    final colors = File('$res/values/colors.xml').readAsStringSync();
    expect(colors,
        contains('<color name="ic_launcher_background">#000000</color>'));
  });
}
