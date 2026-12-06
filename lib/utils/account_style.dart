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
  Icons.payments_outlined,
  Icons.account_balance_wallet_outlined,
  Icons.account_balance_wallet,
  Icons.wallet,
  Icons.credit_card,
  Icons.account_balance,
  Icons.qr_code_scanner,
  Icons.contactless,
  Icons.currency_exchange,
  Icons.monetization_on,
  Icons.card_membership,
  Icons.store,
];

IconData? accountIconFromCode(int? code) {
  if (code == null) return null;
  for (final icon in accountIconChoices) {
    if (icon.codePoint == code) return icon;
  }
  return null;
}
