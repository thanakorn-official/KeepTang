import 'package:flutter/material.dart';
import '../../widgets/pattern_background.dart';

import '../../utils/l10n.dart';
import '../../utils/money.dart';
import '../onboarding_state.dart';
import '../onboarding_widgets.dart';
import 'payment_sheet.dart';
import '../../widgets/scramble_text.dart';

class PaymentsStep extends StatelessWidget {
  const PaymentsStep({
    super.key,
    required this.state,
    required this.onContinue,
    required this.onSkip,
    required this.onBack,
  });
  final OnboardingState state;
  final VoidCallback onContinue;
  final VoidCallback onSkip;
  final VoidCallback onBack;

  Future<void> _open(BuildContext context, {PaymentDraft? initial}) async {
    final draft = await showPaymentSheet(
      context,
      initial: initial,
      validator: state.validatePayment,
    );
    if (draft != null) state.upsertPayment(draft);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final payments = state.payments;
    return StepScaffold(
      pattern: BgPattern.grid,
      icon: Icons.account_balance_wallet_rounded,
      title: T.get('obPaymentsTitle'),
      subtitle: T.get('obPaymentsDesc'),
      stepNumber: state.stepNumber,
      stepCount: state.stepCount,
      onBack: onBack,
      primaryLabel: T.get('obContinue'),
      onPrimary: onContinue,
      onSkip: onSkip,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (payments.isEmpty)
            Card(
              color: scheme.secondaryContainer.withValues(alpha: .5),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  Icon(Icons.lightbulb_outline_rounded, color: scheme.primary),
                  const SizedBox(width: 12),
                  Expanded(child: ScrambleText(T.get('obPaymentsRecommend'))),
                ]),
              ),
            ),
          for (final p in payments)
            AccountCard(
              type: p.type,
              name: p.name,
              bank: p.bankName,
              balanceText: Money.format(p.balanceSatang, withSymbol: true),
              badge: p.createdFromSlip ? T.get('obFromSlipBadge') : null,
              onTap: () => _open(context, initial: p),
              onDelete: () => state.removePayment(p.id),
            ),
          if (payments.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
              child: Row(children: [
                Expanded(
                    child: ScrambleText(T.get('obTotal'),
                        style: Theme.of(context).textTheme.titleSmall)),
                Text(Money.format(state.totalBalanceSatang, withSymbol: true),
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800)),
              ]),
            ),
          AddCardTile(
              label: T.get('obAddAccount'), onTap: () => _open(context)),
        ],
      ),
    );
  }
}
