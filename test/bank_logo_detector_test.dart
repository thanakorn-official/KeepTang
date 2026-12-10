import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:keeptang/services/slips/bank_logo_detector.dart';

/// Runs the real decode + matching on the sample slips in assets/slip.
///
/// The samples are real people's slips, so they never go into git: where
/// they are missing (a fresh clone, the GitHub release build) these tests
/// are skipped instead of failing.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final noSamples = !Directory('assets/slip').existsSync();

  const truth = {
    'K PLUS': 'KBank',
    'Krungthai NEXT': 'Krungthai',
    'TrueMoney': 'TrueMoney',
  };
  // Logos that are not templates must come back as null.
  const unnamed = ['Dime!', 'PaoTang', 'Rabbit'];

  Future<Map<String, (int, int, int)>> run(
      WidgetTester tester, List<String> apps,
      {int limit = 1000}) async {
    final result = <String, (int, int, int)>{};
    await tester.runAsync(() async {
      for (final app in apps) {
        final files = Directory('assets/slip/$app')
            .listSync()
            .whereType<File>()
            .take(limit)
            .toList();
        var correct = 0, none = 0, wrong = 0;
        for (final f in files) {
          final got = await BankLogoDetector.detect(f.readAsBytesSync());
          final want = truth[app];
          if (got == want) {
            correct++;
          } else if (got == null) {
            none++;
          } else {
            wrong++;
          }
        }
        result[app] = (correct, none, wrong);
        // ignore: avoid_print
        print('$app: ${files.length} slips, correct $correct, '
            'unnamed $none, wrong bank $wrong');
      }
    });
    return result;
  }

  testWidgets('finds the logo of the template banks', (tester) async {
    final r = await run(tester, truth.keys.toList());
    for (final app in truth.keys) {
      final (correct, none, wrong) = r[app]!;
      final total = correct + none + wrong;
      expect(wrong, 0, reason: '$app named as another bank');
      expect(correct / total, greaterThan(app == 'Krungthai NEXT' ? 0.6 : 0.9),
          reason: app);
    }
  }, skip: noSamples, timeout: const Timeout(Duration(minutes: 10)));

  testWidgets('never names a bank for logos it does not know', (tester) async {
    final r = await run(tester, unnamed);
    for (final app in unnamed) {
      final (_, _, wrong) = r[app]!;
      expect(wrong, 0, reason: app);
    }
    final make = await run(tester, ['MAKE by KBank'], limit: 150);
    expect(make['MAKE by KBank']!.$3, lessThanOrEqualTo(3));
  }, skip: noSamples, timeout: const Timeout(Duration(minutes: 10)));
}
