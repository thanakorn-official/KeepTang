import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/category_style.dart';
import 'guest_service.dart';

/// Icon and colour of each payment account exactly as the dashboard shows
/// them. The splash screen reads them too, so the loading chart is drawn with
/// the same colours as the real one and the hand-over does not change anything.
class PaymentStyles {
  PaymentStyles(this.icons, this.colors);

  final Map<String, IconData> icons;
  final Map<String, Color> colors;

  static const unspecified = 'ไม่ระบุ';

  /// The icons a user can pick for an account (saved by code).
  static const selectableIcons = <IconData>[
    Icons.payments_rounded,
    Icons.account_balance_wallet_rounded,
    Icons.account_balance_wallet_rounded,
    Icons.wallet_rounded,
    Icons.credit_card_rounded,
    Icons.account_balance_rounded,
    Icons.qr_code_scanner_rounded,
    Icons.contactless_rounded,
    Icons.currency_exchange_rounded,
    Icons.monetization_on_rounded,
    Icons.card_membership_rounded,
    Icons.store_rounded,
  ];

  /// A name that is not one of the user's accounts is drawn red with a "?".
  IconData iconOf(String payment) =>
      icons[payment] ?? Icons.help_outline_rounded;
  Color colorOf(String payment) => colors[payment] ?? Colors.red;

  static Future<PaymentStyles> load() async {
    final icons = <String, IconData>{unspecified: Icons.help_outline_rounded};
    final colors = <String, Color>{unspecified: Colors.blueGrey};
    try {
      final prefs = await SharedPreferences.getInstance();
      String? read(String key) =>
          prefs.getString(GuestService.workspacePreferenceKey(key));

      final list = read('app_payments_list');
      if (list != null) {
        icons.clear();
        colors.clear();
        for (final item in jsonDecode(list) as List) {
          final name = item.toString();
          icons[name] = CategoryStyle.paymentIcon(name);
          colors[name] = CategoryStyle.paymentColor(name);
        }
      }
      final iconCodes = read('app_payment_icon_codes');
      if (iconCodes != null) {
        (jsonDecode(iconCodes) as Map).forEach((k, v) {
          if (icons.containsKey(k) && v is int) {
            icons[k as String] = selectableIcons.firstWhere(
              (icon) => icon.codePoint == v,
              orElse: () => CategoryStyle.paymentIcon(k),
            );
          }
        });
      }
      final colorValues = read('app_payment_color_values');
      if (colorValues != null) {
        (jsonDecode(colorValues) as Map).forEach((k, v) {
          if (colors.containsKey(k) && v is int) colors[k as String] = Color(v);
        });
      }
    } catch (_) {
      // Unreadable settings: the dashboard falls back to defaults the same way.
    }
    icons.putIfAbsent(unspecified, () => Icons.help_outline_rounded);
    colors.putIfAbsent(unspecified, () => Colors.blueGrey);
    return PaymentStyles(icons, colors);
  }
}

/// One slice of the main page's chart: an account at its current balance.
class ChartSlice {
  const ChartSlice(this.name, this.signed, this.color, this.icon);
  final String name;
  final double signed;
  final Color color;
  final IconData icon;

  /// A negative balance is drawn at its size.
  double get value => signed.abs();
}

/// The main page's chart data from raw transaction documents: every account
/// at its current balance (hidden and deleted entries excluded), in the order
/// accounts first appear in [docs] (newest first), zero balances left out.
List<ChartSlice> mainChartSlices(
    Iterable<Map<String, dynamic>> docs, PaymentStyles styles) {
  final balances = <String, double>{};
  for (final d in docs) {
    if (d['deletedAt'] != null || d['hiddenFromDashboard'] == true) continue;
    final amount = d['amount'];
    if (amount is! num) continue;
    final name = (d['paymentMethod'] ?? 'cash').toString();
    final expense = d['isExpense'] == 1 || d['isExpense'] == true;
    balances[name] = (balances[name] ?? 0.0) +
        (expense ? -amount.toDouble() : amount.toDouble());
  }
  // The user's account order first; names that are not accounts after them.
  final order = styles.icons.keys.toList();
  final entries = balances.entries.toList()
    ..sort((a, b) {
      final ia = order.indexOf(a.key), ib = order.indexOf(b.key);
      return (ia < 0 ? order.length : ia).compareTo(ib < 0 ? order.length : ib);
    });
  return [
    for (final e in entries)
      if (e.value != 0)
        ChartSlice(e.key, e.value, styles.colorOf(e.key), styles.iconOf(e.key)),
  ];
}
