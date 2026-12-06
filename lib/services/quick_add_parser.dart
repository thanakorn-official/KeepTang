import 'smart_memory_service.dart';

/// What a typed line such as "เติมน้ำมัน 500 เมื่อวาน" was understood as.
/// Every field is optional: only what the text really said is filled.
class QuickAddResult {
  const QuickAddResult({
    this.title = '',
    this.amount,
    this.date,
    this.hasTime = false,
    this.isExpense,
    this.category,
    this.categoryFromMemory = false,
    this.payment,
  });

  final String title;
  final double? amount;
  final DateTime? date;
  final bool hasTime;

  /// null = the text did not say; the sheet keeps its current kind.
  final bool? isExpense;

  /// A category suggestion and whether it came from the user's own history
  /// (otherwise it is a keyword guess).
  final String? category;
  final bool categoryFromMemory;
  final String? payment;

  bool get isUsable => title.isNotEmpty && amount != null && amount! > 0;
}

class QuickAddParser {
  QuickAddParser._();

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

  /// Keyword -> default category name. A rule only applies when the user
  /// actually has a category of that name.
  static const _rules = <String, List<String>>{
    'อาหาร': [
      'ข้าว',
      'กิน',
      'อาหาร',
      'กาแฟ',
      'ชา',
      'ชานม',
      'น้ำ',
      'ก๋วยเตี๋ยว',
      'ขนม',
      'ส้มตำ',
      'หมูกระทะ',
      'บุฟเฟ่',
      'เบเกอรี่',
      'ผลไม้',
      'coffee',
      'lunch',
      'dinner',
      'breakfast',
      'food',
    ],
    'เดินทาง': [
      'น้ำมัน',
      'แท็กซี่',
      'bts',
      'mrt',
      'รถ',
      'ทางด่วน',
      'grab',
      'bolt',
      'วิน',
      'ค่ารถ',
      'จอดรถ',
      'taxi',
      'fuel',
      'gas',
    ],
    'ช้อปปิ้ง': [
      'ซื้อ',
      'เสื้อ',
      'กางเกง',
      'รองเท้า',
      'shopee',
      'lazada',
      'ห้าง',
      'shopping',
    ],
    'บิล/ค่าใช้จ่าย': [
      'ค่าไฟ',
      'ค่าน้ำ',
      'ค่าเน็ต',
      'อินเทอร์เน็ต',
      'เน็ต',
      'ค่าโทร',
      'ค่ามือถือ',
      'บิล',
      'internet',
      'bill',
    ],
    'ที่อยู่อาศัย': ['ค่าเช่า', 'ค่าห้อง', 'ค่าหอ', 'ค่างวดบ้าน', 'rent'],
    'สุขภาพ/พยาบาล': ['ยา', 'หมอ', 'โรงพยาบาล', 'ทันตกรรม', 'คลินิก'],
    'ความบันเทิง': [
      'หนัง',
      'เกม',
      'netflix',
      'spotify',
      'youtube',
      'คอนเสิร์ต'
    ],
    'การศึกษา': ['ค่าเรียน', 'หนังสือ', 'คอร์ส', 'ค่าเทอม'],
    'เงินเดือน/รายรับ': ['เงินเดือน', 'โบนัส', 'salary'],
  };

  static const _incomeWords = [
    'เงินเดือน',
    'โบนัส',
    'ได้รับ',
    'รับเงิน',
    'รายรับ',
    'salary',
    'income',
    'ขายได้',
  ];

  /// [categories] are the user's category names; [memory] is optional and
  /// lets a remembered item bring its own category and payment.
  static QuickAddResult parse(
    String input, {
    DateTime? now,
    SmartMemory? memory,
    List<String> categories = const [],
  }) {
    final base = now ?? DateTime.now();
    var text = _digits(input).trim();
    if (text.isEmpty) return const QuickAddResult();

    // ---- income marker --------------------------------------------------
    bool? isExpense;
    if (RegExp(r'^\+\s*').hasMatch(text)) {
      isExpense = false;
      text = text.replaceFirst(RegExp(r'^\+\s*'), '');
    } else if (RegExp(r'^-\s*').hasMatch(text)) {
      isExpense = true;
      text = text.replaceFirst(RegExp(r'^-\s*'), '');
    }

    // ---- time -----------------------------------------------------------
    int? hour, minute;
    final time =
        RegExp(r'(?<!\d)([01]?\d|2[0-3])[:.]([0-5]\d)\s*(?:น\.?)?(?!\d)')
            .firstMatch(text);
    if (time != null) {
      hour = int.parse(time.group(1)!);
      minute = int.parse(time.group(2)!);
      text = text.replaceRange(time.start, time.end, ' ');
    }

    // ---- date -----------------------------------------------------------
    DateTime? day;
    DateTime at(int back) => DateTime(base.year, base.month, base.day)
        .subtract(Duration(days: back));
    final patterns = <(RegExp, DateTime? Function(RegExpMatch))>[
      (RegExp(r'เมื่อวานซืน|เมื่อวานก่อน'), (_) => at(2)),
      (
        RegExp(r'เมื่อวาน(?:นี้)?|yesterday', caseSensitive: false),
        (_) => at(1)
      ),
      (
        RegExp(r'วันนี้|today|เมื่อกี้|ตะกี้', caseSensitive: false),
        (_) => at(0)
      ),
      (
        RegExp(r'(\d{1,2})\s*วัน(?:ก่อน|ที่แล้ว)|(\d{1,2})\s*days?\s*ago',
            caseSensitive: false),
        (m) => at(int.parse(m.group(1) ?? m.group(2)!))
      ),
      (
        RegExp(r'(?<![\d.])(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?(?![\d/])'),
        (m) {
          final d = int.parse(m.group(1)!);
          final mo = int.parse(m.group(2)!);
          var y = m.group(3) == null ? base.year : int.parse(m.group(3)!);
          if (y < 100) y += 2000;
          if (y > 2400) y -= 543; // Buddhist era
          if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
          final candidate = DateTime(y, mo, d);
          if (candidate.month != mo) return null; // 31/2 etc.
          return candidate;
        }
      ),
    ];
    for (final (re, build) in patterns) {
      final m = re.firstMatch(text);
      if (m == null) continue;
      final d = build(m);
      if (d == null) continue;
      day = d;
      text = text.replaceRange(m.start, m.end, ' ');
      break;
    }
    DateTime? date;
    if (day != null || hour != null) {
      final d = day ?? DateTime(base.year, base.month, base.day);
      date = DateTime(
          d.year, d.month, d.day, hour ?? base.hour, minute ?? base.minute);
    }

    // ---- amount ---------------------------------------------------------
    double? amount;
    final unit = RegExp(
        r'(\d[\d,]*(?:\.\d{1,2})?)\s*(k|พัน)?\s*(?:บาท|฿|baht|thb|บ\b|b\b)',
        caseSensitive: false);
    var m = unit.firstMatch(text);
    m ??= RegExp(r'฿\s*(\d[\d,]*(?:\.\d{1,2})?)()').firstMatch(text);
    if (m == null) {
      // No unit: take the last number, "ข้าวมันไก่ 50" / "50 ข้าวมันไก่".
      final all = RegExp(r'(\d[\d,]*(?:\.\d{1,2})?)\s*(k|พัน)?(?![\d])',
              caseSensitive: false)
          .allMatches(text)
          .toList();
      if (all.isNotEmpty) m = all.last;
    }
    if (m != null) {
      var v = double.tryParse(m.group(1)!.replaceAll(',', ''));
      if (v != null && (m.group(2) ?? '').isNotEmpty) v *= 1000;
      amount = v;
      text = text.replaceRange(m.start, m.end, ' ');
    }

    // ---- title ----------------------------------------------------------
    final title = text
        .replaceAll(RegExp(r'[฿:]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    if (isExpense == null &&
        _incomeWords.any((w) => title.toLowerCase().contains(w))) {
      isExpense = false;
    }

    // ---- category / payment: the user's own history first ----------------
    String? category;
    var fromMemory = false;
    String? payment;
    final remembered = memory?.find(title) ??
        (title.isEmpty ? null : (memory?.suggest(title, limit: 1).firstOrNull));
    if (remembered != null) {
      isExpense ??= remembered.isExpense;
      payment = remembered.payment;
      if (remembered.category != null &&
          (categories.isEmpty || categories.contains(remembered.category))) {
        category = remembered.category;
        fromMemory = true;
      }
    }
    if (category == null && title.isNotEmpty) {
      // The longest matching keyword wins ("น้ำมัน" beats "น้ำ").
      final lower = title.toLowerCase();
      var bestLength = 0;
      for (final entry in _rules.entries) {
        if (categories.isNotEmpty && !categories.contains(entry.key)) continue;
        for (final word in entry.value) {
          if (word.length > bestLength && lower.contains(word)) {
            bestLength = word.length;
            category = entry.key;
          }
        }
      }
    }

    return QuickAddResult(
      title: title,
      amount: amount,
      date: date,
      hasTime: hour != null,
      isExpense: isExpense,
      category: category,
      categoryFromMemory: fromMemory,
      payment: payment,
    );
  }
}
