import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart' show languageNotifier;
import '../utils/l10n.dart';
import '../utils/money.dart';

/// Adds thousands separators while typing ("5000" -> "5,000"), allows one
/// decimal point with at most two digits, and a leading minus when
/// [allowNegative].
class GroupedAmountFormatter extends TextInputFormatter {
  GroupedAmountFormatter({this.allowNegative = false});
  final bool allowNegative;

  static String group(String digits) =>
      digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    var text = newValue.text.replaceAll(',', '').replaceAll(' ', '');
    var negative = false;
    if (text.startsWith('-')) {
      if (!allowNegative) return oldValue;
      negative = true;
      text = text.substring(1);
    }
    if (text.isEmpty) {
      final t = negative ? '-' : '';
      return TextEditingValue(
          text: t, selection: TextSelection.collapsed(offset: t.length));
    }
    if (!RegExp(r'^\d*\.?\d{0,2}$').hasMatch(text)) return oldValue;
    final dot = text.indexOf('.');
    var whole = dot == -1 ? text : text.substring(0, dot);
    final rest = dot == -1 ? '' : text.substring(dot);
    // No leading zeros ("007" -> "7"), but keep "0" and "0.5".
    whole = whole.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    if (whole.length > 9) return oldValue;
    final out = '${negative ? '-' : ''}${group(whole)}$rest';
    return TextEditingValue(
        text: out, selection: TextSelection.collapsed(offset: out.length));
  }
}

/// Reads an amount out in Thai words, the way it is written on a cheque:
/// 5,000 -> "ห้าพันบาทถ้วน", 1,021.50 -> "หนึ่งพันยี่สิบเอ็ดบาทห้าสิบสตางค์".
String thaiBahtText(int satang) {
  const digit = [
    'ศูนย์',
    'หนึ่ง',
    'สอง',
    'สาม',
    'สี่',
    'ห้า',
    'หก',
    'เจ็ด',
    'แปด',
    'เก้า'
  ];
  const place = ['', 'สิบ', 'ร้อย', 'พัน', 'หมื่น', 'แสน'];

  String six(int n, {required bool hasHigher}) {
    final s = '$n';
    final b = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final d = s.codeUnitAt(i) - 48;
      final pos = s.length - 1 - i;
      if (d == 0) continue;
      if (pos == 1 && d == 1) {
        b.write('สิบ');
      } else if (pos == 1 && d == 2) {
        b.write('ยี่สิบ');
      } else if (pos == 0 && d == 1 && (s.length > 1 || hasHigher)) {
        b.write('เอ็ด');
      } else {
        b.write('${digit[d]}${place[pos]}');
      }
    }
    return b.toString();
  }

  String number(int n, {bool hasHigher = false}) {
    if (n >= 1000000) {
      final low = n % 1000000;
      return '${number(n ~/ 1000000)}ล้าน'
          '${low == 0 ? '' : six(low, hasHigher: true)}';
    }
    return six(n, hasHigher: hasHigher);
  }

  final negative = satang < 0;
  final abs = satang.abs();
  final whole = abs ~/ 100;
  final st = abs % 100;
  final b = StringBuffer(negative ? 'ลบ' : '');
  if (whole == 0 && st == 0) return 'ศูนย์บาทถ้วน';
  if (whole > 0) b.write('${number(whole)}บาท');
  b.write(st == 0 ? 'ถ้วน' : '${number(st)}สตางค์');
  return b.toString();
}

/// The "money in the account now" box: one big centred amount with
/// separators added as you type, the amount read back in words so it can
/// be checked at a glance, and quick buttons for round amounts.
class BalanceInputBox extends StatelessWidget {
  const BalanceInputBox({
    super.key,
    required this.controller,
    required this.tint,
    required this.onChanged,
    this.onSubmitted,
    this.error,
    this.enabled = true,
    this.allowNegative = false,
  });

  final TextEditingController controller;
  final Color tint;
  final VoidCallback onChanged;
  final VoidCallback? onSubmitted;
  final String? error;
  final bool enabled;
  final bool allowNegative;

  void _set(int satang) {
    final text = Money.format(satang).replaceFirst(RegExp(r'\.00$'), '');
    controller.value = TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: text.length));
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final satang = Money.parse(controller.text, allowNegative: true);
    final color = error != null ? scheme.error : tint;
    final words = satang == null
        ? null
        : languageNotifier.value == 'en'
            ? Money.format(satang, withSymbol: true)
            : thaiBahtText(satang);

    Widget quick(String label, VoidCallback onTap) => ActionChip(
          label: Text(label,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          onPressed: enabled ? onTap : null,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          side: BorderSide(color: tint.withValues(alpha: .35)),
          backgroundColor: scheme.surface,
        );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [color.withValues(alpha: .13), color.withValues(alpha: .04)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: color.withValues(alpha: .45), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: color.withValues(alpha: .16),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(Icons.savings_rounded, color: color, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(T.get('balBoxTitle'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800)),
            ),
            if (enabled && controller.text.isNotEmpty)
              IconButton(
                tooltip: T.get('balBoxClear'),
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
                icon: Icon(Icons.backspace_rounded,
                    size: 20, color: scheme.onSurfaceVariant),
              ),
          ]),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(Money.symbol,
                  style: TextStyle(
                      fontSize: 32, fontWeight: FontWeight.w800, color: color)),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: controller,
                  enabled: enabled,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.numberWithOptions(
                      decimal: true, signed: allowNegative),
                  inputFormatters: [
                    GroupedAmountFormatter(allowNegative: allowNegative)
                  ],
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => onChanged(),
                  onSubmitted: (_) => onSubmitted?.call(),
                  style: TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface),
                  decoration: InputDecoration(
                    hintText: '0',
                    hintStyle: TextStyle(
                        color: scheme.onSurfaceVariant.withValues(alpha: .35)),
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 6),
                  ),
                ),
              ),
              const SizedBox(width: 38),
            ],
          ),
          // The amount read back in words, so a missing or extra zero shows.
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            child: Text(
              error ?? words ?? T.get('balBoxHint'),
              key: ValueKey(error ?? words ?? ''),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: words != null || error != null
                    ? FontWeight.w700
                    : FontWeight.w400,
                color: error != null
                    ? scheme.error
                    : words != null
                        ? color
                        : scheme.onSurfaceVariant,
              ),
            ),
          ),
          if (enabled) ...[
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final add in const [100, 500, 1000, 5000])
                  quick('+${GroupedAmountFormatter.group('$add')}',
                      () => _set((satang ?? 0) + add * 100)),
                if (allowNegative && satang != null && satang != 0)
                  quick('±', () => _set(-satang)),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Row(children: [
            Icon(Icons.info_outline_rounded,
                size: 16, color: scheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Expanded(
              child: Text(T.get('balBoxHelp'),
                  style: TextStyle(
                      fontSize: 12.5, color: scheme.onSurfaceVariant)),
            ),
          ]),
        ],
      ),
    );
  }
}
