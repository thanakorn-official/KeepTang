import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/app_tokens.dart';

/// A little preview card for choosing the light or dark theme.
class ThemeModeTile extends StatelessWidget {
  const ThemeModeTile({
    super.key,
    required this.dark,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final bool dark;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = dark ? const Color(0xFF0E1013) : const Color(0xFFF2F2F7);
    final card = dark ? const Color(0xFF171A20) : Colors.white;
    final ink = dark ? Colors.white : Colors.black87;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: InkWell(
        borderRadius: AppRadius.circularMd,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.minTap),
          child: AnimatedContainer(
            duration: AppMotion.duration(context, AppMotion.short),
            curve: AppMotion.standard,
            padding: const EdgeInsets.all(AppSpacing.sm + 2),
            decoration: BoxDecoration(
              borderRadius: AppRadius.circularMd,
              border: Border.all(
                color: selected ? scheme.primary : scheme.outlineVariant,
                width: selected ? 2.5 : AppElevation.hairlineWidth,
              ),
            ),
            child: Column(children: [
              Container(
                height: 64,
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: AppRadius.circularSm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                        width: 34,
                        height: 6,
                        decoration: BoxDecoration(
                            color: ink.withValues(alpha: .7),
                            borderRadius: BorderRadius.circular(3))),
                    const SizedBox(height: 6),
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                            color: card,
                            borderRadius: BorderRadius.circular(6)),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                    size: 16, color: selected ? scheme.primary : null),
                const SizedBox(width: 6),
                Text(label,
                    style: TextStyle(
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w600)),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}
