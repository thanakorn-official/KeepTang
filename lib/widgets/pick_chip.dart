import 'package:flutter/material.dart';

import '../utils/app_tokens.dart';
import 'disc.dart';

/// A category or an account to pick. It wears the same coloured disc as in
/// the list of entries; the picked one turns to the page's opposite, so it
/// is found at once whatever colours lie around it.
class PickChip extends StatelessWidget {
  const PickChip({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.selected,
    this.count,
    this.onTap,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool selected;

  /// How many entries have it, where that is worth knowing.
  final int? count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: count == null ? label : '$label, $count',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected
            ? scheme.inverseSurface
            : theme.inputDecorationTheme.fillColor,
        borderRadius: AppRadius.circularMd,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(7, 7, 13, 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconDisc(icon, color, size: 28),
                const SizedBox(width: 9),
                Flexible(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color:
                          selected ? scheme.onInverseSurface : scheme.onSurface,
                    ),
                  ),
                ),
                if ((count ?? 0) > 0) ...[
                  const SizedBox(width: 7),
                  Text('$count',
                      style: TextStyle(
                          fontSize: 14.5,
                          color: selected
                              ? scheme.onInverseSurface
                              : scheme.onSurfaceVariant)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
