import 'package:flutter/material.dart';

import '../models/payment_account.dart';
import '../utils/l10n.dart';
import '../widgets/pattern_background.dart';
import '../widgets/scramble_text.dart';

IconData iconForAccountType(PaymentAccountType type) => switch (type) {
      PaymentAccountType.bank => Icons.account_balance,
      PaymentAccountType.eWallet => Icons.account_balance_wallet,
      PaymentAccountType.cash => Icons.payments_outlined,
    };

String labelForAccountType(PaymentAccountType type) => T.get(switch (type) {
      PaymentAccountType.bank => 'obTypeBank',
      PaymentAccountType.eWallet => 'obTypeWallet',
      PaymentAccountType.cash => 'obTypeCash',
    });

/// Shared frame for every onboarding step: progress, title, scrollable body
/// and a bottom action bar. Content is capped in width for tablets/web.
class StepScaffold extends StatelessWidget {
  const StepScaffold({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.stepNumber,
    this.stepCount,
    this.onBack,
    this.primaryLabel,
    this.onPrimary,
    this.busy = false,
    this.onSkip,
    this.skipHint,
    this.pattern = BgPattern.grid,
  });

  final String title;
  final String? subtitle;
  final Widget child;
  final int? stepNumber;
  final int? stepCount;
  final VoidCallback? onBack;
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final bool busy;
  final VoidCallback? onSkip;
  final String? skipHint;
  final BgPattern pattern;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PatternBackground(
      pattern: pattern,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          scrolledUnderElevation: 0,
          automaticallyImplyLeading: false,
          leading: onBack == null
              ? null
              : IconButton(
                  tooltip: T.get('obBack'),
                  icon: const Icon(Icons.arrow_back),
                  onPressed: busy ? null : onBack,
                ),
          title: stepNumber == null
              ? null
              : Semantics(
                  label:
                      '${T.get('obStep')} $stepNumber ${T.get('obOf')} $stepCount',
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: stepNumber! / stepCount!,
                      minHeight: 8,
                    ),
                  ),
                ),
          actions: [
            if (stepNumber != null)
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Center(
                  child: Text('$stepNumber/$stepCount',
                      style: theme.textTheme.labelLarge),
                ),
              ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                      children: [
                        Text(title,
                            style: theme.textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        if (subtitle != null) ...[
                          const SizedBox(height: 8),
                          Text(subtitle!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant)),
                        ],
                        const SizedBox(height: 20),
                        child,
                      ],
                    ),
                  ),
                  if (primaryLabel != null || onSkip != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (primaryLabel != null)
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: FilledButton(
                                onPressed: busy ? null : onPrimary,
                                child: busy
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2.5))
                                    : Text(primaryLabel!),
                              ),
                            ),
                          if (onSkip != null)
                            TextButton(
                              onPressed: busy ? null : onSkip,
                              child: ScrambleText(T.get('obSkip')),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ChoiceCard extends StatelessWidget {
  const ChoiceCard({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Card(
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: scheme.primary.withValues(alpha: .12),
                  child: Icon(icon, color: scheme.primary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(description,
                          style: TextStyle(
                              color: scheme.onSurfaceVariant, height: 1.3)),
                    ],
                  ),
                ),
                Icon(selected ? Icons.check_circle : Icons.circle_outlined,
                    color: selected ? scheme.primary : scheme.outline),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows a validation error text field row with consistent styling.
InputDecoration obDecoration(String label, {String? error, String? helper}) =>
    InputDecoration(
      labelText: label,
      errorText: error,
      helperText: helper,
      helperMaxLines: 3,
      errorMaxLines: 3,
      border: const OutlineInputBorder(),
    );

/// Brand colours for the banks/wallets the slip reader recognises.
const _bankColors = <String, Color>{
  'KBank': Color(0xFF138F2D),
  'SCB': Color(0xFF4E2E7F),
  'Krungthai': Color(0xFF1BA5E0),
  'Bangkok Bank': Color(0xFF1E4598),
  'Krungsri': Color(0xFFC99700),
  'TTB': Color(0xFFEF6C00),
  'GSB': Color(0xFFEB198D),
  'CIMB': Color(0xFF7B1E2B),
  'UOB': Color(0xFF0B3A82),
  'KKP': Color(0xFF2E7D93),
  'TrueMoney': Color(0xFFFF7A00),
  'PromptPay': Color(0xFF1D4F91),
  'LINE Pay': Color(0xFF06A94D),
  'ShopeePay': Color(0xFFEE4D2D),
  'PaoTang': Color(0xFF0E8FA3),
  'Rabbit': Color(0xFFE5398B),
};

/// One-tap bank shortcuts offered when adding an account.
const quickBankNames = <String>[
  'KBank',
  'SCB',
  'Krungthai',
  'Bangkok Bank',
  'Krungsri',
  'TTB',
  'GSB',
  'CIMB',
  'UOB',
  'KKP',
];

/// One-tap e-wallet shortcuts offered when adding an account.
const quickWalletNames = <String>[
  'TrueMoney',
  'PaoTang',
  'LINE Pay',
  'ShopeePay',
  'Rabbit',
];

/// Every shortcut, banks first.
const quickBanks = <String>[...quickBankNames, ...quickWalletNames];

/// Shortcuts grouped as "banks" and "e-wallets": each group has a tinted
/// header and brand-coloured pills; the chosen pill fills with its brand
/// colour.
class BankShortcutGroups extends StatelessWidget {
  const BankShortcutGroups({
    super.key,
    required this.selected,
    required this.onPick,
  });

  final String selected;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _group(context, Icons.account_balance_rounded, T.get('obGroupBanks'),
              PaymentAccountType.bank, quickBankNames),
          const SizedBox(height: 12),
          _group(
              context,
              Icons.account_balance_wallet_rounded,
              T.get('obGroupWallets'),
              PaymentAccountType.eWallet,
              quickWalletNames),
        ],
      );

  Widget _group(BuildContext context, IconData icon, String title,
      PaymentAccountType type, List<String> names) {
    final scheme = Theme.of(context).colorScheme;
    final tint = accountColor(type, null);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tint.withValues(alpha: .22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: tint.withValues(alpha: .16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 16, color: tint),
            ),
            const SizedBox(width: 8),
            Text(title,
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: scheme.onSurface)),
          ]),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final name in names)
                _pill(context, name, type, name == selected),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pill(BuildContext context, String name, PaymentAccountType type,
      bool isSelected) {
    final scheme = Theme.of(context).colorScheme;
    final brand = accountColor(type, name);
    return Semantics(
      button: true,
      selected: isSelected,
      label: name,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => onPick(name),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.fromLTRB(6, 5, 12, 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              color: isSelected ? brand : scheme.surface,
              border:
                  Border.all(color: isSelected ? brand : scheme.outlineVariant),
              boxShadow: [
                if (isSelected)
                  BoxShadow(
                      color: brand.withValues(alpha: .35),
                      blurRadius: 8,
                      offset: const Offset(0, 3)),
              ],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              CircleAvatar(
                radius: 12,
                backgroundColor:
                    isSelected ? Colors.white : brand.withValues(alpha: .16),
                child: isSelected
                    ? Icon(Icons.check_rounded, size: 15, color: brand)
                    : Text(name.characters.first.toUpperCase(),
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: brand)),
              ),
              const SizedBox(width: 7),
              Text(name,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight:
                          isSelected ? FontWeight.w800 : FontWeight.w600,
                      color: isSelected ? Colors.white : scheme.onSurface)),
            ]),
          ),
        ),
      ),
    );
  }
}

Color accountColor(PaymentAccountType type, String? bank) {
  final fromBank = bank == null ? null : _bankColors[bank];
  if (fromBank != null) return fromBank;
  return switch (type) {
    PaymentAccountType.bank => const Color(0xFF1565C0),
    PaymentAccountType.eWallet => const Color(0xFF6A1B9A),
    PaymentAccountType.cash => const Color(0xFF2E7D32),
  };
}

/// Wallet-style gradient card for one payment account.
class AccountCard extends StatelessWidget {
  const AccountCard({
    super.key,
    required this.type,
    required this.name,
    required this.balanceText,
    this.bank,
    this.onTap,
    this.onDelete,
    this.badge,
    this.colorOverride,
    this.iconOverride,
    this.actions = const [],
    this.footer,
  });

  /// Small line at the bottom of the card (for example the balance date).
  final String? footer;

  /// Icon buttons shown at the card's top right, left to right.
  final List<Widget> actions;

  /// Custom colour / icon chosen for this account.
  final Color? colorOverride;
  final IconData? iconOverride;
  final PaymentAccountType type;
  final String name;
  final String? bank;
  final String balanceText;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final base = colorOverride ?? accountColor(type, bank);
    final hsl = HSLColor.fromColor(base);
    final dark =
        hsl.withLightness((hsl.lightness - .16).clamp(0.0, 1.0)).toColor();
    return Semantics(
      button: onTap != null,
      label: '$name, $balanceText',
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            colors: [base, dark],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          boxShadow: [
            BoxShadow(
                color: base.withValues(alpha: .28),
                blurRadius: 14,
                offset: const Offset(0, 6)),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 8, 8),
              child: Column(children: [
                Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .2),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(iconOverride ?? iconForAccountType(type),
                          color: Colors.white),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(
                            [labelForAccountType(type), if (bank != null) bank!]
                                .join(' · '),
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: .8),
                                fontSize: 12),
                          ),
                          const SizedBox(height: 10),
                          Text(balanceText,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                    if (actions.isNotEmpty)
                      Row(mainAxisSize: MainAxisSize.min, children: actions),
                    if (badge != null)
                      Container(
                        margin: const EdgeInsets.only(right: 4),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .22),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(badge!,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 11)),
                      ),
                    if (onDelete != null)
                      IconButton(
                        tooltip: T.get('obDelete'),
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: onDelete,
                      ),
                  ],
                ),
                if (footer != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 8, 10, 8),
                      child: Text(footer!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: .75),
                              fontSize: 11)),
                    ),
                  )
                else
                  const SizedBox(height: 8),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dashed "add" tile used under lists of cards.
class AddCardTile extends StatelessWidget {
  const AddCardTile({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: label,
      // Its own Material, so the ink is painted (and clipped) with the tile
      // instead of on the page behind the scrolling list.
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Ink(
            padding: const EdgeInsets.symmetric(vertical: 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                  color: scheme.primary.withValues(alpha: .5), width: 1.5),
              color: scheme.primary.withValues(alpha: .06),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_circle_outline, color: scheme.primary),
                const SizedBox(width: 8),
                Text(label,
                    style: TextStyle(
                        color: scheme.primary, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
