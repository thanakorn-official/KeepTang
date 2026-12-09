import 'legacy_icons.dart';
import 'package:flutter/material.dart';

/// Colours an account can be given (what the dashboard also lists).
const accountColorChoices = <Color>[
  Colors.orange,
  Colors.blue,
  Colors.purple,
  Colors.green,
  Colors.redAccent,
  Colors.teal,
  Colors.pink,
  Colors.amber,
  Colors.cyan,
  Colors.indigo,
  Colors.brown,
  Colors.blueGrey,
];

/// Icons an account can be given. The dashboard resolves a saved icon code
/// against this same list, so every choice must stay in it.
const accountIconChoices = <IconData>[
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

IconData? accountIconFromCode(int? code) {
  if (code == null) return null;
  for (final icon in accountIconChoices) {
    if (icon.codePoint == LegacyIcons.upgrade(code)) return icon;
  }
  return null;
}
