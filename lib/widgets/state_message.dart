import 'package:flutter/material.dart';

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
        padding:
            EdgeInsets.symmetric(horizontal: 32, vertical: compact ? 20 : 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: circle,
              height: circle,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: .12),
                shape: BoxShape.circle,
              ),
              child: Icon(glyph, size: circle * .46, color: tint),
            ),
            SizedBox(height: compact ? 12 : 16),
            Text(title,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: compact ? 16 : 18, fontWeight: FontWeight.w800)),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(message!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 14,
                      height: 1.35,
                      color: scheme.onSurfaceVariant)),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              FilledButton.tonalIcon(
                onPressed: onAction,
                icon: Icon(actionIcon ?? Icons.refresh_rounded),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
