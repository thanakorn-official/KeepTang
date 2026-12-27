import 'package:flutter/material.dart';
import '../../widgets/pattern_background.dart';

import '../../services/onboarding_service.dart';
import '../../utils/l10n.dart';
import '../onboarding_config.dart';
import '../onboarding_state.dart';
import '../onboarding_widgets.dart';
import '../../widgets/scramble_text.dart';
import '../../utils/dispose_later.dart';

class CategoriesStep extends StatelessWidget {
  const CategoriesStep({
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

  Future<void> _editCustom(BuildContext context,
      {CategoryChoice? existing}) async {
    final controller = TextEditingController(text: existing?.name ?? '');
    var kind = existing?.kind ?? CategoryKind.expense;
    String? error;
    await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: ScrambleText(
              T.get(existing == null ? 'obAddCustom' : 'obEditCategory')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SegmentedButton<CategoryKind>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                      value: CategoryKind.expense,
                      label: ScrambleText(T.get('expense'))),
                  ButtonSegment(
                      value: CategoryKind.income,
                      label: ScrambleText(T.get('income'))),
                ],
                selected: {kind},
                onSelectionChanged: (s) => setLocal(() => kind = s.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                maxLength: 30,
                decoration: obDecoration(T.get('obCategoryName'), error: error),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: ScrambleText(T.get('obCancel'))),
            FilledButton(
              onPressed: () {
                final err = existing == null
                    ? state.addCustomCategory(controller.text, kind)
                    : state.editCustomCategory(existing.name, controller.text,
                        kind: kind);
                if (err == null) {
                  Navigator.pop(ctx, true);
                } else {
                  setLocal(() => error = T.get(switch (err) {
                        CategoryError.empty => 'obCatEmpty',
                        CategoryError.tooLong => 'obCatLong',
                        CategoryError.duplicate => 'obCatDuplicate',
                        CategoryError.reserved => 'obCatReserved',
                      }));
                }
              },
              child: ScrambleText(T.get('save')),
            ),
          ],
        ),
      ),
    );
    disposeAfterClose([controller]);
  }

  Widget _grid(List<Widget> cards) => LayoutBuilder(
        builder: (context, box) {
          const gap = 10.0;
          final width = (box.maxWidth - gap) / 2;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final c in cards) SizedBox(width: width, child: c),
            ],
          );
        },
      );

  Widget _section(BuildContext context, CategoryKind kind) {
    final defaults =
        state.config.defaultCategories.where((c) => c.kind == kind).toList();
    final custom = state.customCategories.where((c) => c.kind == kind).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 10),
          child: ScrambleText(
            T.get(kind == CategoryKind.expense
                ? 'obExpenseCats'
                : 'obIncomeCats'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        _grid([
          for (final c in defaults)
            _CategoryCard(
              label: c.label,
              icon: c.icon,
              color: c.color,
              selected: state.isSelected(c.name),
              onTap: () => state.toggleDefault(c.name),
            ),
          for (final c in custom)
            _CategoryCard(
              label: c.name,
              icon: Icons.category_rounded,
              color: Color(c.colorValue),
              selected: true,
              customTag: T.get('obCustom'),
              onTap: () => _editCustom(context, existing: c),
              onDelete: () => state.deleteCustomCategory(c.name),
            ),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return StepScaffold(
      pattern: BgPattern.grid,
      icon: Icons.category_rounded,
      title: T.get('obCategoriesTitle'),
      stepNumber: state.stepNumber,
      stepCount: state.stepCount,
      onBack: onBack,
      primaryLabel: T.get('obContinue'),
      onPrimary: onContinue,
      onSkip: onSkip,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TextButton(
                  onPressed: () => state.setAllDefaults(true),
                  child: ScrambleText(T.get('obSelectAll'))),
              TextButton(
                  onPressed: () => state.setAllDefaults(false),
                  child: ScrambleText(T.get('obClearAll'))),
            ],
          ),
          _section(context, CategoryKind.expense),
          _section(context, CategoryKind.income),
          const SizedBox(height: 16),
          AddCardTile(
              label: T.get('obAddCustom'), onTap: () => _editCustom(context)),
        ],
      ),
    );
  }
}

/// Selectable category card: coloured icon, name and a check badge.
class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
    this.onDelete,
    this.customTag,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onDelete;
  final String? customTag;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: selected
              ? color.withValues(alpha: .14)
              : scheme.surfaceContainerLow,
          border: Border.all(
            color: selected ? color : scheme.outlineVariant,
            width: selected ? 2 : 1,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor:
                        color.withValues(alpha: selected ? .9 : .18),
                    child: Icon(icon,
                        size: 20, color: selected ? Colors.white : color),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, height: 1.2)),
                        if (customTag != null)
                          Text(customTag!,
                              style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  if (onDelete != null)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      tooltip: T.get('obDelete'),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: onDelete,
                    )
                  else
                    Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.circle_outlined,
                      size: 22,
                      color: selected ? color : scheme.outline,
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
