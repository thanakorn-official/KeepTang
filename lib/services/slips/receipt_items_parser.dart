/// One line of a printed receipt.
class ReceiptItem {
  const ReceiptItem({
    required this.name,
    required this.quantity,
    required this.total,
    this.unitPrice,
  });

  final String name;
  final int quantity;

  /// The price printed for one piece, when the receipt shows it.
  final double? unitPrice;

  /// The line total as printed.
  final double total;
}

/// Pulls product lines out of raw receipt OCR text. It reads only what is
/// printed: a line needs a name and a price, and totals / tax / change
/// lines are never reported as products.
class ReceiptItemsParser {
  ReceiptItemsParser._();

  static const _thaiDigits = '๐๑๒๓๔๕๖๗๘๙';

  static String _digits(String s) {
    final b = StringBuffer();
    for (final r in s.runes) {
      final c = String.fromCharCode(r);
      final i = _thaiDigits.indexOf(c);
      b.write(i >= 0 ? '$i' : c);
    }
    return b.toString();
  }

  static final _skip = RegExp(
      r'รวม|ทั้งสิ้น|สุทธิ|ภาษี|vat|total|subtotal|sub total|change|เงินทอน|ทอน|'
      r'เงินสด|cash|รับเงิน|ส่วนลด|discount|ค่าบริการ|service|แต้ม|point|'
      r'tax\s*id|เลขประจำตัว|โทร|tel|สาขา|branch|วันที่|date|เวลา|time|'
      r'receipt|ใบเสร็จ|ใบกำกับ|invoice|pos|cashier|พนักงาน|บัตร|card|'
      r'visa|master|promptpay|qr|จำนวน|amount|ค่าธรรมเนียม|fee|โอน|สำเร็จ|อ้างอิง|ref',
      caseSensitive: false);

  static final _price = RegExp(
      r'(\d{1,3}(?:,\d{3})*|\d+)(?:\.(\d{2}))?\s*(?:บาท|฿|b)?\s*$',
      caseSensitive: false);

  static List<ReceiptItem> parse(String raw) {
    final items = <ReceiptItem>[];
    for (var line in raw.split(RegExp(r'[\r\n]+'))) {
      line = _digits(line).trim();
      if (line.length < 4 || _skip.hasMatch(line)) continue;
      final m = _price.firstMatch(line);
      if (m == null) continue;
      // A bare integer is only a price when it is clearly separated from
      // the name; otherwise it is likely part of the name (a size, a code).
      final hasDecimals = m.group(2) != null;
      final before = line.substring(0, m.start);
      if (!hasDecimals &&
          !RegExp(r'\s{2,}|\t|[xX×@]\s*$').hasMatch(before) &&
          !RegExp(r'\s$').hasMatch(before)) {
        continue;
      }
      final total = double.tryParse(
          '${m.group(1)!.replaceAll(',', '')}${hasDecimals ? '.${m.group(2)}' : ''}');
      if (total == null || total <= 0 || total > 1000000) continue;

      var name = before.trim();
      var qty = 1;
      double? unit;

      // "2 x 35.00   70.00" / "35.00 x 2"
      final mult =
          RegExp(r'(\d+)\s*[xX×@]\s*(\d+(?:\.\d{1,2})?)\s*$').firstMatch(name);
      final lead = RegExp(r'^(\d{1,2})\s*[xX×]?\s+(?=\D)').firstMatch(name);
      if (mult != null) {
        qty = int.parse(mult.group(1)!);
        unit = double.tryParse(mult.group(2)!);
        name = name.substring(0, mult.start).trim();
      } else if (lead != null) {
        qty = int.parse(lead.group(1)!);
        name = name.substring(lead.end).trim();
      }
      // "2 x ขนมปัง   35.00   70.00": the unit price sits before the total.
      final tail = RegExp(r'\s+(\d+(?:\.\d{1,2})?)$').firstMatch(name);
      if (tail != null && unit == null) {
        final t = double.tryParse(tail.group(1)!);
        if (t != null && (t * qty - total).abs() < 0.011) {
          unit = t;
          name = name.substring(0, tail.start);
        }
      }
      if (unit == null && qty > 1) unit = total / qty;
      name = name
          .replaceAll(RegExp(r'[\s.\-_*:|]+$'), '')
          .replaceAll(RegExp(r'^[\s.\-_*:|]+'), '')
          .replaceAll(RegExp(r'\s+'), ' ');
      if (!RegExp(r'[A-Za-z฀-๿]{2,}').hasMatch(name)) continue;
      items.add(ReceiptItem(
        name: name,
        quantity: qty < 1 ? 1 : qty,
        total: total,
        unitPrice: unit,
      ));
    }
    return items;
  }
}
