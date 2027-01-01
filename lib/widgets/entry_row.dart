import 'package:flutter/material.dart';

import '../utils/app_tokens.dart';
import '../utils/readable.dart';

/// One entry of the list: what it was, when and what kind; on the right how
/// much and from which account. The entries of a group lie on one surface, so [first]
/// and [last] round its corners.
class EntryRow extends StatelessWidget {
  const EntryRow({
    super.key,
    required this.title,
    required this.when,
    required this.category,
    required this.account,
    required this.amount,
    required this.amountColor,
    required this.icon,
    required this.color,
    this.badge,
    this.selected = false,
    this.hidden = false,
    this.first = false,
    this.last = false,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
  });

  final String title;
  final String when;
  final String category;
  final String account;
  final String amount;
  final Color amountColor;
  final IconData icon;
  final Color color;

  /// Something the entry asks of the user, in the app's accent.
  final String? badge;
  final bool selected;
  final bool hidden;
  final bool first;
  final bool last;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;

  static const _round = Radius.circular(AppRadius.lg);

  static BorderRadius shape({required bool first, required bool last}) =>
      BorderRadius.vertical(
        top: first ? _round : Radius.zero,
        bottom: last ? _round : Radius.zero,
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final quiet = colors.onSurfaceVariant;
    final ink = hidden ? quiet : colors.onSurface;
    final disc = selected
        ? colors.primary
        : hidden
            ? colors.surfaceContainerHighest
            : Readable.underWhite(color, ratio: 3);
    final glyph = selected
        ? colors.onPrimary
        : hidden
            ? quiet
            : Colors.white;
    final large = Readable.largeText(context);
    final money = Text(amount,
        maxLines: 1,
        style: TextStyle(
            fontSize: 16,
            height: 1.35,
            fontWeight: FontWeight.w700,
            color: hidden ? quiet : amountColor));
    final small = TextStyle(fontSize: 13, height: 1.4, color: quiet);
    final name = Text(title,
        maxLines: large ? 3 : 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
            fontSize: 15.5,
            height: 1.4,
            fontWeight: FontWeight.w600,
            color: ink));
    final corners = shape(first: first, last: last);
    return Material(
      color: selected
          ? Color.alphaBlend(
              colors.primary.withValues(alpha: .10), theme.cardColor)
          : theme.cardColor,
      borderRadius: corners,
      child: InkWell(
        borderRadius: corners,
        onTap: onTap,
        onLongPress: onLongPress,
        onSecondaryTap: onSecondaryTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
          child: Row(children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(shape: BoxShape.circle, color: disc),
              child: Icon(
                  selected
                      ? Icons.check_rounded
                      : hidden
                          ? Icons.visibility_off_rounded
                          : icon,
                  size: 20,
                  color: glyph),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Container(
                constraints: const BoxConstraints(minHeight: 64),
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: last
                    ? null
                    : BoxDecoration(
                        border: Border(
                            bottom: BorderSide(
                                color: DividerTheme.of(context).color ??
                                    theme.dividerColor))),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (large) ...[
                      name,
                      money,
                      Text('$when  $category', style: small),
                      Text(account, style: small),
                    ] else
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                name,
                                // The day first: the days stand in a column,
                                // and the category is in the picture too.
                                Text.rich(
                                  TextSpan(text: when, children: [
                                    TextSpan(
                                        text: '  $category',
                                        style: TextStyle(color: ink)),
                                  ]),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: small,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              money,
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 110),
                                child: Text(account,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: small),
                              ),
                            ],
                          ),
                        ],
                      ),
                    if (badge != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(badge!,
                            style: small.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colors.primary)),
                      ),
                  ],
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
