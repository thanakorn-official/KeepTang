import 'package:flutter/material.dart';

import '../widgets/info_button.dart';

import '../models/payment_account.dart';
import '../utils/l10n.dart';
import '../widgets/glow_badge.dart';
import '../widgets/pattern_background.dart';
import '../widgets/scramble_text.dart';

IconData iconForAccountType(PaymentAccountType type) => switch (type) {
      PaymentAccountType.bank => Icons.account_balance_rounded,
      PaymentAccountType.eWallet => Icons.account_balance_wallet_rounded,
      PaymentAccountType.cash => Icons.payments_rounded,
    };

String labelForAccountType(PaymentAccountType type) => T.get(switch (type) {
      PaymentAccountType.bank => 'obTypeBank',
      PaymentAccountType.eWallet => 'obTypeWallet',
      PaymentAccountType.cash => 'obTypeCash',
    });

/// Where the user is in setup: one segment per step, filled up to this
/// one, and "3/7" after it.
class StepProgress extends StatelessWidget {
  const StepProgress(
      {super.key, required this.stepNumber, required this.stepCount});

  final int stepNumber;
  final int stepCount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(children: [
      Expanded(
        child: Semantics(
          label: '${T.get('obStep')} $stepNumber ${T.get('obOf')} $stepCount',
          child: Row(
            children: [
              for (var i = 1; i <= stepCount; i++)
                Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 350),
                    curve: Curves.easeOutCubic,
                    height: 6,
                    margin: EdgeInsets.only(right: i == stepCount ? 0 : 5),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      color: i <= stepNumber
                          ? scheme.primary
                          : scheme.outlineVariant.withValues(alpha: .55),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(width: 12),
      ExcludeSemantics(
        child: Text('$stepNumber/$stepCount',
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: scheme.onSurfaceVariant, fontWeight: FontWeight.w700)),
      ),
    ]);
  }
}

/// Shared frame for every onboarding step: a round back button, a segmented
/// progress bar, a big title, a scrollable body and a bottom action panel.
/// Content is capped in width for tablets/web.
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
    this.icon,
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

  /// Optional icon shown in a tinted tile above the title.
  final IconData? icon;

  Widget _topBar(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 20, 4),
      child: Row(
        children: [
          if (onBack != null)
            Material(
              color: scheme.surfaceContainerHigh,
              shape:
                  CircleBorder(side: BorderSide(color: scheme.outlineVariant)),
              child: IconButton(
                tooltip: T.get('obBack'),
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: busy ? null : onBack,
              ),
            )
          else
            const SizedBox(width: 48, height: 48),
          const SizedBox(width: 14),
          if (stepNumber != null)
            Expanded(
                child: StepProgress(
                    stepNumber: stepNumber!, stepCount: stepCount!))
          else
            const Spacer(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return PatternBackground(
      pattern: pattern,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  _topBar(context),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(24, 18, 24, 20),
                      children: [
                        RiseIn(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (icon != null) ...[
                                Container(
                                  width: 56,
                                  height: 56,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        scheme.primary,
                                        scheme.secondary,
                                      ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderRadius: BorderRadius.circular(18),
                                    boxShadow: [
                                      BoxShadow(
                                          color: scheme.primary
                                              .withValues(alpha: .35),
                                          blurRadius: 16,
                                          offset: const Offset(0, 6)),
                                    ],
                                  ),
                                  child: Icon(icon,
                                      color: scheme.onPrimary, size: 28),
                                ),
                                const SizedBox(height: 18),
                              ],
                              // No paragraph under the title: what the step
                              // is for sits behind an "i" when it needs
                              // saying at all.
                              Row(children: [
                                Flexible(
                                  child: Text(title,
                                      style: theme.textTheme.headlineMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              height: 1.15)),
                                ),
                                if (subtitle != null)
                                  InfoButton(subtitle!, title: title),
                              ]),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        RiseIn(
                            delay: const Duration(milliseconds: 90),
                            child: child),
                      ],
                    ),
                  ),
                  if (primaryLabel != null || onSkip != null)
                    Container(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 14),
                      decoration: BoxDecoration(
                        color: scheme.surface.withValues(alpha: .92),
                        border: Border(
                            top: BorderSide(
                                color: scheme.outlineVariant
                                    .withValues(alpha: .6))),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (primaryLabel != null)
                            SizedBox(
                              width: double.infinity,
                              height: 56,
                              child: FilledButton(
                                onPressed: busy ? null : onPrimary,
                                style: FilledButton.styleFrom(
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(18)),
                                ),
                                child: busy
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2.5))
                                    : Text(primaryLabel!,
                                        style: const TextStyle(fontSize: 16)),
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
      child: Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                color: selected
                    ? scheme.primary.withValues(alpha: .10)
                    : scheme.surfaceContainer,
                border: Border.all(
                    color: selected ? scheme.primary : scheme.outlineVariant,
                    width: selected ? 2 : 1),
                boxShadow: [
                  if (selected)
                    BoxShadow(
                        color: scheme.primary.withValues(alpha: .20),
                        blurRadius: 18,
                        offset: const Offset(0, 6)),
                ],
              ),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      gradient: selected
                          ? LinearGradient(
                              colors: [scheme.primary, scheme.secondary],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight)
                          : null,
                      color: selected
                          ? null
                          : scheme.primary.withValues(alpha: .12),
                    ),
                    child: Icon(icon,
                        size: 28,
                        color: selected ? scheme.onPrimary : scheme.primary),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
                  InfoButton(description, title: title),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                        selected
                            ? Icons.check_circle_rounded
                            : Icons.circle_rounded,
                        key: ValueKey(selected),
                        color: selected ? scheme.primary : scheme.outline),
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

/// Shows a validation error text field row with consistent styling.
/// The setup forms' input box: rounded and filled (from the theme), with
/// an optional example inside. With an example the label always sits on
/// the border, so the example is visible before typing.
InputDecoration obDecoration(String label,
        {String? error, String? helper, String? hint}) =>
    InputDecoration(
      labelText: label,
      hintText: hint,
      floatingLabelBehavior: hint == null ? null : FloatingLabelBehavior.always,
      labelStyle: const TextStyle(fontWeight: FontWeight.w600),
      errorText: error,
      helperText: helper,
      helperMaxLines: 3,
      errorMaxLines: 3,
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
    this.actionsKey,
  });

  /// Small line at the bottom of the card (for example the balance date).
  final String? footer;

  /// Icon buttons shown at the card's top right, left to right.
  final List<Widget> actions;

  /// Marks the row of buttons (a tour points at it).
  final Key? actionsKey;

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
    final buttons = [
      ...actions,
      if (onDelete != null)
        CardAction(
            icon: Icons.close_rounded,
            tooltip: T.get('obDelete'),
            onPressed: onDelete!),
    ];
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
              padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top line: icon, name and type on the left; the badge and
                  // the buttons sit together in one row at the top right.
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: .2),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(iconOverride ?? iconForAccountType(type),
                            size: 22, color: Colors.white),
                      ),
                      const SizedBox(width: 12),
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
                            Text(
                              [
                                labelForAccountType(type),
                                if (bank != null) bank!
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: Colors.white.withValues(alpha: .8),
                                  fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      if (badge != null)
                        Container(
                          margin: const EdgeInsets.only(left: 6),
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
                      if (buttons.isNotEmpty)
                        Container(
                          key: actionsKey,
                          margin: const EdgeInsets.only(left: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .14),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: buttons),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // The balance always stays on one line: a long amount
                  // shrinks to fit instead of wrapping.
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: SizedBox(
                      width: double.infinity,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(balanceText,
                            maxLines: 1,
                            softWrap: false,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 24,
                                fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),
                  if (footer != null) ...[
                    const SizedBox(height: 4),
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Text(footer!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: .75),
                              fontSize: 11)),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small white icon button for the row at an [AccountCard]'s top right.
/// Compact, so four of them fit beside the name and the balance below
/// never has to wrap.
class CardAction extends StatelessWidget {
  const CardAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        iconSize: 20,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 36, height: 36),
        style: IconButton.styleFrom(
            tapTargetSize: MaterialTapTargetSize.shrinkWrap),
        icon: Icon(icon, color: Colors.white),
      );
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
                Icon(Icons.add_circle_outline_rounded, color: scheme.primary),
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
