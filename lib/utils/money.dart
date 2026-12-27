/// THB amounts are kept as integer satang (1 THB = 100 satang) so that
/// balance arithmetic never accumulates floating point error.
class Money {
  Money._();

  static const currencyCode = 'THB';
  static const symbol = '฿';

  /// Largest amount accepted from user input (999,999,999.99 THB).
  static const maxSatang = 99999999999;

  /// Converts a legacy `double` baht amount (as stored by existing
  /// transactions) to satang, rounding to the nearest satang.
  static int fromBaht(num baht) => (baht * 100).round();

  static double toBaht(int satang) => satang / 100;

  /// Parses user input such as `1,234.5`, `฿ 50`, `0`. Returns null when
  /// invalid. Rejects more than 2 decimals, negatives (unless
  /// [allowNegative]) and values beyond [maxSatang].
  static int? parse(String input, {bool allowNegative = false}) {
    var text = input.trim().replaceAll(',', '').replaceAll(symbol, '').trim();
    if (text.isEmpty) return null;
    var negative = false;
    if (text.startsWith('-')) {
      if (!allowNegative) return null;
      negative = true;
      text = text.substring(1);
    }
    final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(text);
    if (match == null) return null;
    final whole = int.tryParse(match.group(1)!);
    if (whole == null) return null;
    final fraction = (match.group(2) ?? '').padRight(2, '0');
    final satang = whole * 100 + int.parse(fraction.isEmpty ? '0' : fraction);
    if (satang > maxSatang) return null;
    return negative ? -satang : satang;
  }

  /// `189000` -> `฿1,890`, `184575` -> `฿1,845.75`: satang only when there
  /// are any, never rounded away.
  static String short(int satang) {
    final full = format(satang.abs());
    return '${satang < 0 ? '-' : ''}$symbol'
        '${full.endsWith('.00') ? full.substring(0, full.length - 3) : full}';
  }

  /// `1234567` -> `12,345.67`
  static String format(int satang, {bool withSymbol = false}) {
    final negative = satang < 0;
    final abs = satang.abs();
    final whole = (abs ~/ 100).toString();
    final grouped = whole.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    final text = '$grouped.${(abs % 100).toString().padLeft(2, '0')}';
    return '${negative ? '-' : ''}${withSymbol ? symbol : ''}$text';
  }
}
