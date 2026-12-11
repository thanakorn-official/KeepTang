import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every bottom sheet goes through showSafeSheet, which keeps its buttons
/// above the system navigation bar. A raw showModalBottomSheet put the
/// new-accounts sheet's "next" button under it on an edge-to-edge phone.
void main() {
  test('no bottom sheet skips showSafeSheet', () {
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.replaceAll('\\', '/').endsWith('widgets/safe_sheet.dart')) {
        continue;
      }
      final src = f.readAsStringSync();
      if (RegExp(
              r'\bshowModalBottomSheet\s*<|\bshowModalBottomSheet\s*\(|\bshowBottomSheet\s*\(')
          .hasMatch(src)) {
        offenders.add(f.path);
      }
    }
    expect(offenders, isEmpty);
  });
}
