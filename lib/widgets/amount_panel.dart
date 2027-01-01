import 'package:flutter/material.dart';

import '../utils/app_tokens.dart';
import 'kind_tabs.dart';

/// The ground under an amount that is typed: the same filled box as every
/// other field, only bigger. The kind's colour is on the figure alone.
abstract final class AmountPanel {
  static BoxDecoration ground(BuildContext context, {bool error = false}) {
    final theme = Theme.of(context);
    return BoxDecoration(
      color: theme.inputDecorationTheme.fillColor,
      borderRadius: AppRadius.circularLg,
      border: Border.all(
          width: 1.5,
          color: error ? theme.colorScheme.error : Colors.transparent),
    );
  }

  /// The kind's colour for writing: lighter on a dark page.
  static Color ink(BuildContext context, TxKind kind) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return switch (kind) {
      TxKind.expense => dark ? const Color(0xFFFF7A7E) : kindColor(kind),
      TxKind.income => dark ? const Color(0xFF3CC781) : kindColor(kind),
      TxKind.transfer => dark ? const Color(0xFF8DB2FF) : kindColor(kind),
    };
  }

  static const figure = TextStyle(
    fontFamily: AppTypography.display,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );
}
