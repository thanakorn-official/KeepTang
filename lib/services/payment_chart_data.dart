import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/account_style.dart';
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
            icons[k as String] = accountIconChoices.firstWhere(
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
