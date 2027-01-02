import 'package:flutter/material.dart';

import '../utils/app_tokens.dart';
import '../utils/l10n.dart';
import '../utils/readable.dart';

/// What a page is for, along its bottom: under the thumb, and in the way of
/// nothing. On the main page that is adding an entry, by hand or by a slip.
class AddBar extends StatelessWidget {
  const AddBar({
    super.key,
    required this.onAdd,
    this.label,
    this.onScan,
    this.above,
    this.addKey,
    this.scanKey,
  });

  final VoidCallback onAdd;

  /// What is added, other than an entry.
  final String? label;

  /// Reads slips; null where the app cannot (the web, Windows).
  final VoidCallback? onScan;

  /// Something to say right over the bar, such as an undo.
  final Widget? above;
  final Key? addKey;
  final Key? scanKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (above != null) ...[
                  above!,
                  const SizedBox(height: AppSpacing.sm),
                ],
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      key: addKey,
                      style: FilledButton.styleFrom(
                          minimumSize: const Size(64, 52),
                          textStyle: const TextStyle(
                              fontFamily: AppTypography.text,
                              fontSize: 17,
                              fontWeight: FontWeight.w600)),
                      onPressed: onAdd,
                      icon: const Icon(Icons.add_rounded, size: 22),
                      label: Text(label ?? T.get('addShort')),
                    ),
                  ),
                  if (onScan != null) ...[
                    const SizedBox(width: AppSpacing.sm),
                    Tooltip(
                      message: T.get('scanShort'),
                      child: FilledButton(
                        key: scanKey,
                        style: FilledButton.styleFrom(
                            minimumSize: const Size(56, 52),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            backgroundColor: colors.surfaceContainerHighest,
                            foregroundColor: colors.onSurface,
                            textStyle: const TextStyle(
                                fontFamily: AppTypography.text,
                                fontSize: 17,
                                fontWeight: FontWeight.w600)),
                        onPressed: onScan,
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.document_scanner_rounded, size: 20),
                          // Large text needs the room for the other button.
                          if (!Readable.largeText(context)) ...[
                            const SizedBox(width: 8),
                            Text(T.get('scanShort')),
                          ],
                        ]),
                      ),
                    ),
                  ],
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
