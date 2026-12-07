// ignore_for_file: avoid_print, avoid_relative_lib_imports
// Measures SlipOcrParser against OCR text dumps whose file names carry the
// printed reference (K PLUS). Usage:
//   dart run tool/slip_bench.dart <dir with "K PLUS__<ref>.<ext>.txt" files>
import 'dart:io';

import '../lib/services/slip_ocr_parser.dart';

void main(List<String> args) {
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
