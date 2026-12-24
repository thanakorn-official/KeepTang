import 'package:flutter/material.dart';
import '../../widgets/pattern_background.dart';

import '../../services/guest_service.dart';
import '../../services/slips/slip_reader_service.dart';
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

  /// One part of the setup: its icon, what was chosen in a glance (chips,
  /// not sentences) and, on the right, whether it is set. The whole card
  /// opens that step again.
  Widget _section(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required Color tint,
    required String title,
    required bool done,
    required Widget body,
    required OnboardingStep editStep,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: key,
          onTap: busy ? null : () => onEdit(editStep),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: tint),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Flexible(
                          child: Text(title,
                              style: const TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w800)),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                            done
                                ? Icons.check_circle_rounded
                                : Icons.remove_circle_outline_rounded,
                            size: 18,
                            color: done
                                ? const Color(0xFF1FA463)
                                : scheme.outline),
                      ]),
                      const SizedBox(height: 8),
                      body,
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child:
                      Icon(Icons.edit_rounded, size: 20, color: scheme.primary),
                ),
                const SizedBox(width: 6),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String text, Color tint) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: tint.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: tint),
          const SizedBox(width: 5),
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700, color: tint)),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final chosen = state.chosenCategories;
    final payments = state.payments;
    final slips = state.stagedSlips;
    final expense = chosen.where((c) => c.kind == CategoryKind.expense).length;
    final income = chosen.where((c) => c.kind == CategoryKind.income).length;
    const green = Color(0xFF1FA463);
    final skipped =
        _chip(Icons.schedule_rounded, T.get('obSkippedShort'), scheme.outline);
    return StepScaffold(
      pattern: BgPattern.grid,
      icon: Icons.fact_check_rounded,
      title: T.get('obReviewTitle'),
      subtitle: T.get('obReviewInfo'),
      stepNumber: state.stepNumber,
      stepCount: state.stepCount,
      onBack: onBack,
      busy: busy,
      primaryLabel: T.get('obContinue'),
      onPrimary: onFinish,
      child: Column(
        children: [
          _section(
            context,
            key: const ValueKey('review-categories'),
            icon: Icons.category_rounded,
            tint: Colors.deepPurple,
            title: T.get('obCategoriesLabel'),
            done: chosen.isNotEmpty,
            editStep: OnboardingStep.categories,
            body: chosen.isEmpty
                ? skipped
                : Wrap(spacing: 8, runSpacing: 8, children: [
                    _chip(
                        Icons.arrow_upward_rounded,
                        '${T.get('expense')} $expense',
                        const Color(0xFFE53935)),
                    _chip(Icons.arrow_downward_rounded,
                        '${T.get('income')} $income', green),
                  ]),
          ),
          _section(
            context,
            key: const ValueKey('review-accounts'),
            icon: Icons.account_balance_wallet_rounded,
            tint: scheme.primary,
            title: T.get('obAccountsLabel'),
            done: payments.isNotEmpty,
            editStep: OnboardingStep.payments,
            body: payments.isEmpty ? skipped : AccountDonut(accounts: payments),
          ),
          if (SlipReaderService.supported)
            _section(
              context,
              key: const ValueKey('review-slips'),
              icon: Icons.document_scanner_rounded,
              tint: green,
              title: T.get('obSlipPrefs'),
              done: state.autoScanEnabled || slips.isNotEmpty,
              editStep: OnboardingStep.slips,
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    _chip(
                        Icons.document_scanner_rounded,
                        '${T.get('obAutoScan')} · ${T.get(state.autoScanEnabled ? 'autoScanOnShort' : 'autoScanOffShort')}',
                        state.autoScanEnabled ? green : scheme.outline),
                    if (slips.isNotEmpty)
                      _chip(
                          Icons.receipt_long_rounded,
                          T.count(
                              'obSlipsReady', state.stagedTransactions.length),
                          scheme.primary),
                  ]),
                  if (slips.isNotEmpty) ...[
                    const SizedBox(height: 10),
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
