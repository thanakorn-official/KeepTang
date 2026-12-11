import 'package:flutter/material.dart';
import '../../widgets/pattern_background.dart';

import '../../services/guest_service.dart';
import '../../utils/l10n.dart';
import '../../widgets/glow_badge.dart';
import '../onboarding_config.dart';
import '../onboarding_state.dart';
import '../account_donut.dart';
import '../onboarding_widgets.dart';
import '../../widgets/slip_preview.dart';
import 'package:flutter/services.dart';
import '../../widgets/scramble_text.dart';

class ReviewStep extends StatelessWidget {
  const ReviewStep({
    super.key,
    required this.state,
    required this.busy,
    required this.errorKey,
    required this.onFinish,
    required this.onBack,
    required this.onEdit,
  });
  final OnboardingState state;
  final bool busy;
  final String? errorKey;
  final VoidCallback onFinish;
  final VoidCallback onBack;
  final ValueChanged<OnboardingStep> onEdit;

  Widget _row(BuildContext context, String label, Widget value,
      OnboardingStep? editStep) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color:
                              Theme.of(context).colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 4),
                  value,
                ],
              ),
            ),
            if (editStep != null)
              TextButton(
                  onPressed: busy ? null : () => onEdit(editStep),
                  child: ScrambleText(T.get('obEdit'))),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chosen = state.chosenCategories;
    final skipped = ScrambleText(T.get('obSkippedLater'));
    final payments = state.payments;
    final slips = state.stagedSlips;
    return StepScaffold(
      pattern: BgPattern.grid,
      icon: Icons.fact_check_rounded,
      title: T.get('obReviewTitle'),
      stepNumber: state.stepNumber,
      stepCount: state.stepCount,
      onBack: onBack,
      busy: busy,
      primaryLabel: T.get('obContinue'),
      onPrimary: onFinish,
      child: Column(
        children: [
          _row(
              context,
              T.get('obCategoriesLabel'),
              Text(
                '${T.get('expense')}: ${chosen.where((c) => c.kind == CategoryKind.expense).length}'
                ' · ${T.get('income')}: ${chosen.where((c) => c.kind == CategoryKind.income).length}',
              ),
              OnboardingStep.categories),
          _row(
            context,
            '${T.get('obAccountsLabel')} · ${T.get('obInitialBalances')}',
            payments.isEmpty ? skipped : AccountDonut(accounts: payments),
            OnboardingStep.payments,
          ),
          _row(
            context,
            T.get('obSlipPrefs'),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ScrambleText(T.get(
                    state.autoScanEnabled ? 'obAutoScanOn' : 'obAutoScanOff')),
                if (slips.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                      '${T.get('obStagedSlips')}: ${state.stagedTransactions.length}'),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 76,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: slips.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (_, i) => SlipThumb(
                          path: slips[i].imagePath, bank: slips[i].bank),
                    ),
                  ),
                ],
              ],
            ),
            OnboardingStep.slips,
          ),
          if (errorKey != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: ScrambleText(T.get(errorKey!),
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            ),
        ],
      ),
    );
  }
}

class FinishStep extends StatelessWidget {
  const FinishStep({super.key, required this.isGuest, required this.onEnter});
  final bool isGuest;
  final VoidCallback onEnter;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return StepScaffold(
      pattern: BgPattern.grid,
      title: T.get('obDoneTitle'),
      subtitle: T.get('obDoneDesc'),
      primaryLabel: T.get('obEnterApp'),
      onPrimary: onEnter,
      child: Column(
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.elasticOut,
            builder: (context, t, child) =>
                Transform.scale(scale: t.clamp(0.0, 1.2), child: child),
            child: GlowBadge(
              size: 96,
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [scheme.primary, scheme.secondary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Icon(Icons.check_rounded,
                    size: 56, color: scheme.onPrimary),
              ),
            ),
          ),
          const SizedBox(height: 20),
          if (isGuest && GuestService.hasActiveGuest)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ScrambleText(T.get('obGuestIdLabel'),
                        style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 8),
                    Row(children: [
                      Expanded(
                        child: SelectableText(GuestService.recoveryCode,
                            style: const TextStyle(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w700)),
                      ),
                      IconButton(
                        tooltip: T.get('copyGuestId'),
                        icon: const Icon(Icons.copy_rounded),
                        onPressed: () async {
                          await Clipboard.setData(
                              ClipboardData(text: GuestService.recoveryCode));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                content: ScrambleText(T.get('guestIdCopied'))));
                          }
                        },
                      ),
                    ]),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
