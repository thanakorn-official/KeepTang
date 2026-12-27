import 'package:flutter/material.dart';

import '../utils/app_tokens.dart';
import 'motion.dart';

enum StateKind { empty, error, success }

/// The one way a page says "nothing here yet", "that did not work" or
/// "done": an icon in a soft circle, a short heading, at most one line
/// more, and the one thing to do about it.
class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.kind,
    required this.title,
    this.message,
    this.icon,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
    this.compact = false,
  });

  final StateKind kind;
  final String title;
  final String? message;
  final IconData? icon;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  /// Inside a list or card rather than filling a page.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final tint = switch (kind) {
      StateKind.empty => scheme.primary,
      StateKind.error => scheme.error,
      StateKind.success => const Color(0xFF1FA463),
    };
    final glyph = icon ??
        switch (kind) {
          StateKind.empty => Icons.inbox_rounded,
          StateKind.error => Icons.cloud_off_rounded,
          StateKind.success => Icons.check_circle_rounded,
        };
    final circle = compact ? 56.0 : 76.0;
    return Semantics(
      liveRegion: kind != StateKind.empty,
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpacing.xl,
          vertical: compact ? AppSpacing.lg : AppSpacing.xxl,
        ),
        child: FadeSwitcher(
          child: KeyedSubtree(
            key: ValueKey('${kind.name}:$title:${message ?? ''}'),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                StaggeredEntrance(
                  index: 0,
                  child: Container(
                    width: circle,
                    height: circle,
                    decoration: BoxDecoration(
                      color: tint.withValues(alpha: .12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(glyph, size: circle * .46, color: tint),
                  ),
                ),
                SizedBox(height: compact ? AppSpacing.md : AppSpacing.lg),
                StaggeredEntrance(
                  index: 1,
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: textTheme.titleMedium?.copyWith(
                          fontSize: compact ? 16 : 18,
                          fontWeight: FontWeight.w800,
                        ) ??
                        TextStyle(
                          fontSize: compact ? 16 : 18,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
                if (message != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  StaggeredEntrance(
                    index: 2,
                    child: Text(
                      message!,
                      textAlign: TextAlign.center,
                      style: textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ) ??
                          TextStyle(
                            fontSize: 14,
                            height: 1.42,
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                ],
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  StaggeredEntrance(
                    index: 3,
                    child: FilledButton.tonalIcon(
                      onPressed: onAction,
                      style: FilledButton.styleFrom(
                        minimumSize: AppSizes.minButtonSize,
                      ),
                      icon: Icon(actionIcon ?? Icons.refresh_rounded),
                      label: Text(actionLabel!),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
