// ignore_for_file: avoid_print, avoid_relative_lib_imports
// Measures SlipOcrParser against OCR text dumps whose file names carry the
// printed reference (K PLUS). Usage:
//   dart run tool/slip_bench.dart <dir with "K PLUS__<ref>.<ext>.txt" files>
import 'dart:io';

import '../lib/services/slips/slip_ocr_parser.dart';

void main(List<String> args) {
  if (args.isNotEmpty && args.first == '--dates') return datesMain(args[1]);
  if (args.isNotEmpty && args.first == '--coverage') {
    return coverageMain(args[1]);
  }
  final dir = Directory(args.isEmpty ? 'ocr' : args.first);
  var total = 0, exact = 0, wrong = 0, none = 0, ocrHasIt = 0;
  final misses = <String>[];
  for (final f in dir.listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    if (!name.startsWith('K PLUS__')) continue;
    final expected = name.substring('K PLUS__'.length).split('.').first;
    final text = f.readAsStringSync();
    total++;
    final flat = text.replaceAll(RegExp(r'\s+'), '');
    if (flat.contains(expected)) ocrHasIt++;
    var result = SlipOcrParser.parse(text);
    // Optional crop passes (one file per slip, passes separated by \f).
    final cropFile =
        File('${args.length > 1 ? args[1] : 'codepass'}/K PLUS__$expected.txt');
    if (cropFile.existsSync()) {
      final code =
          SlipOcrParser.fromCodePasses(cropFile.readAsStringSync().split('\f'));
      if (code != null) result = SlipOcrParser.merge(result, code);
    }
    final got = result.transactionNumber;
    if (got == expected) {
      exact++;
    } else if (got == null) {
      none++;
      misses.add('$expected -> (none)');
    } else {
      wrong++;
      misses.add('$expected -> $got');
    }
  }
  print('K PLUS slips: $total, exact: $exact, wrong: $wrong, none: $none, '
      'OCR text contained exact code: $ocrHasIt');
  print('accuracy ${(100 * exact / total).toStringAsFixed(1)}%  '
      '(ceiling given OCR: ${(100 * ocrHasIt / total).toStringAsFixed(1)}%)');
  misses.sort();
  misses.forEach(print);
}

/// Date accuracy for the wallets whose file names carry the slip time.
/// Run: `dart run tool/slip_bench.dart --dates <ocr dir>`
void datesMain(String dirPath) {
  final dir = Directory(dirPath);
  for (final app in ['TrueMoney', 'Rabbit', 'PaoTang']) {
    var total = 0, ok = 0;
    final bad = <String>[];
    for (final f in dir.listSync().whereType<File>()) {
      final name = f.uri.pathSegments.last;
      if (!name.startsWith('${app}__')) continue;
      final m = app == 'PaoTang'
          ? RegExp(r'PaoTang_(\d{4})_(\d\d)_(\d\d) (\d\d)_(\d\d)')
              .firstMatch(name)
          : app == 'TrueMoney'
              ? RegExp(r'(\d{4})-(\d\d)-(\d\d)_(\d\d)\.(\d\d)').firstMatch(name)
              : RegExp(r'Slip(\d{4})-(\d\d)-(\d\d)T(\d\d)_(\d\d)')
                  .firstMatch(name);
      if (m == null) continue;
      total++;
      final exp = DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!),
          int.parse(m[4]!), int.parse(m[5]!));
      final got = SlipOcrParser.parse(f.readAsStringSync()).date;
      if (got != null &&
          got.difference(exp).abs() <= const Duration(seconds: 60)) {
        ok++;
      } else {
        bad.add('$exp -> $got');
      }
    }
    print('$app dates: $ok / $total');
    bad.forEach(print);
  }
}

/// Slips per app where no amount / date was found at all (no ground truth
/// needed). Run: `dart run tool/slip_bench.dart --coverage <ocr dir>`
void coverageMain(String dirPath) {
  final stats = <String, List<int>>{};
  final missing = <String>[];
  for (final f in Directory(dirPath).listSync().whereType<File>()) {
    final name = f.uri.pathSegments.last;
    final app = name.split('__').first;
    if (app.startsWith('MAKE')) continue;
    final r = SlipOcrParser.parse(f.readAsStringSync());
    final s = stats.putIfAbsent(app, () => [0, 0, 0]);
    s[0]++;
    if (r.amount != null) s[1]++;
    if (r.date != null) s[2]++;
    if (r.amount == null) missing.add(name);
  }
  stats.forEach(
      (app, s) => print('$app: ${s[0]} slips, amount ${s[1]}, date ${s[2]}'));
  for (final n in missing) {
    print("no amount: $n");
  }
}
