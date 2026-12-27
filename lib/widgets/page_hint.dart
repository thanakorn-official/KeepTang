import 'package:flutter/material.dart';

import '../utils/app_tokens.dart';
import '../utils/readable.dart';

/// A page's one hint: a single short line right under its heading. Every
/// page keeps its help in this one spot instead of scattering it about.
class PageHint extends StatelessWidget {
  const PageHint(
    this.text, {
    super.key,
    this.icon = Icons.lightbulb_outline_rounded,
    this.padding = const EdgeInsets.only(bottom: AppSpacing.md),
  });

  final String text;
  final IconData icon;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: padding,
      child: Row(children: [
        Icon(icon, size: 17, color: scheme.primary),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            text,
            maxLines: Readable.largeText(context) ? 4 : 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurfaceVariant,
                ),
          ),
        ),
      ]),
    );
  }
}

/// A section heading inside a page: a short accent bar and a bold title,
/// with an optional count or action at the end.
class SectionTitle extends StatelessWidget {
  const SectionTitle(
    this.title, {
    super.key,
    this.trailing,
    this.padding = const EdgeInsets.fromLTRB(2, AppSpacing.lg, 2, 10),
  });

  final String title;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: padding,
      child: Row(children: [
        Container(
          width: AppSpacing.xs,
          height: 18,
          decoration: BoxDecoration(
            color: scheme.primary,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(
            title,
            maxLines: Readable.largeText(context) ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.title(scheme.onSurface, fontSize: 16),
          ),
        ),
        if (trailing != null) trailing!,
      ]),
    );
  }
}
