import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/l10n.dart';
import 'scramble_text.dart';

enum TxKind { expense, income, transfer }

/// Expense red, income green, transfer blue: the same everywhere a kind is
/// chosen or shown.
Color kindColor(TxKind k) => switch (k) {
      TxKind.expense => const Color(0xFFE53935),
      TxKind.income => const Color(0xFF2E9E5B),
      TxKind.transfer => const Color(0xFF3D6FD8),
    };

/// Expense | income | transfer, as on the main page's "add" sheet. The
/// chosen tab fills with its kind's colour.
class KindTabs extends StatelessWidget {
  const KindTabs({super.key, required this.kind, required this.onChanged});

  final TxKind kind;

  /// Null while it cannot be changed (saving).
  final ValueChanged<TxKind>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget tab(TxKind k, IconData icon, String key) {
      final selected = kind == k;
      final c = kindColor(k);
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: GestureDetector(
            key: ValueKey('kind-${k.name}'),
            onTap: onChanged == null ? null : () => onChanged!(k),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                color: selected ? c : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon,
                      size: 18,
                      color: selected ? Colors.white : scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Flexible(
                    child: ScrambleText(T.get(key),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color:
                              selected ? Colors.white : scheme.onSurfaceVariant,
                        )),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: .6),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(children: [
        tab(TxKind.expense, Icons.arrow_upward_rounded, 'expense'),
        tab(TxKind.income, Icons.arrow_downward_rounded, 'income'),
        tab(TxKind.transfer, Icons.swap_horiz_rounded, 'transfer'),
      ]),
    );
  }
}

/// Swiping sideways anywhere on [child] moves between the kinds in tab
/// order: left goes to the next one (expense → income → transfer), right
/// back. Sideways scrolling inside [child] still wins.
class KindSwipe extends StatelessWidget {
  const KindSwipe({
    super.key,
    required this.kind,
    required this.onChanged,
    required this.child,
  });

  final TxKind kind;
  final ValueChanged<TxKind>? onChanged;
  final Widget child;

  static TxKind? step(TxKind from, int by) {
    final i = from.index + by;
    if (i < 0 || i >= TxKind.values.length) return null;
    return TxKind.values[i];
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragEnd: onChanged == null
          ? null
          : (d) {
              final v = d.primaryVelocity ?? 0;
              if (v.abs() < 250) return;
              final next = step(kind, v < 0 ? 1 : -1);
              if (next == null) return;
              HapticFeedback.selectionClick();
              onChanged!(next);
            },
      child: child,
    );
  }
}
