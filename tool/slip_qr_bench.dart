// ignore_for_file: avoid_print, avoid_relative_lib_imports
// Measures SlipQr on QR payloads decoded from the sample slips.
// Usage: dart run tool/slip_qr_bench.dart <qr.json>
// qr.json: {"<app folder>": [["file", [["QRCode", "<payload>"], ...]], ...]}
// (made with any QR decoder; the payloads hold real references, so the
// file stays outside the repository).
import 'dart:convert';
import 'dart:io';

import '../lib/services/slips/slip_qr.dart';

const _truth = {
  'K PLUS': 'KBank',
  'MAKE by KBank': 'KBank',
  'Krungthai NEXT': 'Krungthai',
  'PaoTang': 'PaoTang',
  'Dime!': 'Dime',
  'TrueMoney': 'TrueMoney',
  'Rabbit': 'Rabbit',
};

// The bank behind each app, for "right bank" when only the code is known.
const _bankOf = {'PaoTang': 'Krungthai', 'Dime': 'KKP', 'TrueMoney': null};

void main(List<String> args) {
  final data = jsonDecode(File(args.first).readAsStringSync()) as Map;
  for (final entry in data.entries) {
    final app = entry.key as String;
    final want = _truth[app];
    var total = 0, found = 0, alone = 0, bank = 0, withText = 0;
    for (final row in entry.value as List) {
      total++;
      final codes = row[1] is List ? row[1] as List : const [];
      final qr = SlipQr.firstOf([for (final c in codes) c[1] as String]);
      if (qr == null) continue;
      found++;
      final byCode = SlipQr.resolveIssuer(qr);
      if (byCode == want) alone++;
      if (byCode == want || byCode == _bankOf[want]) bank++;
      // When the text names the app (what the parser does on these slips).
      if (SlipQr.resolveIssuer(qr, textIssuer: want) == want) withText++;
    }
    print('$app: $total slips, code found $found, '
        'right app by code alone $alone, right bank by code alone $bank, '
        'right app with text $withText');
  }
}
