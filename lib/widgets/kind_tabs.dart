import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/app_tokens.dart';
import '../utils/l10n.dart';
import '../utils/readable.dart';
import 'scramble_text.dart';

enum TxKind { expense, income, transfer }

/// Expense red, income green, transfer blue: the same everywhere a kind is
/// chosen or shown.
Color kindColor(TxKind k) => switch (k) {
      TxKind.expense => const Color(0xFFD32F2F),
      TxKind.income => const Color(0xFF1B7A43),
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
    final animDuration = AppMotion.duration(context, AppMotion.medium);

    Widget tab(TxKind k, IconData icon, String key) {
      final selected = kind == k;
      final c = kindColor(k);
      final foreground = selected ? Colors.white : scheme.onSurfaceVariant;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: InkWell(
            key: ValueKey('kind-${k.name}'),
            borderRadius: AppRadius.circularSm,
            onTap: onChanged == null
                ? null
                : () {
                    HapticFeedback.selectionClick();
                    onChanged!(k);
                  },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: AppSizes.minTap),
              child: AnimatedContainer(
                duration: animDuration,
                curve: AppMotion.standard,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: AppSpacing.md,
                ),
                decoration: BoxDecoration(
                  color: selected ? c : Colors.transparent,
                  borderRadius: AppRadius.circularSm,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // With large text the word needs the whole tab.
                    if (!Readable.largeText(context)) ...[
                      Icon(icon, size: 18, color: foreground),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: AnimatedDefaultTextStyle(
                        duration: animDuration,
                        curve: AppMotion.standard,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: foreground,
                        ),
                        child: ScrambleText(
                          T.get(key),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      color: scheme.surfaceContainerHighest.withValues(alpha: .6),
      borderRadius: AppRadius.circularMd,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xs),
        child: Row(children: [
          tab(TxKind.expense, Icons.arrow_upward_rounded, 'expense'),
          tab(TxKind.income, Icons.arrow_downward_rounded, 'income'),
          tab(TxKind.transfer, Icons.swap_horiz_rounded, 'transfer'),
        ]),
      ),
    );
  }
}

/// Swiping sideways anywhere on [child] moves between the kinds in tab
/// order: left goes to the next one (expense → income → transfer), right
/// back. The page follows the finger and slides in from the side it was
/// swiped to.
///
/// It reads the finger directly (a [Listener]) rather than joining the
/// gesture arena, where the text fields that fill most of the sheet would
/// win the drag. A drag that scrolls a sideways list, or that starts out
/// up or down, is left alone.
class KindSwipe extends StatefulWidget {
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
  State<KindSwipe> createState() => _KindSwipeState();
}

class _KindSwipeState extends State<KindSwipe> {
  int? _pointer;
  Offset _start = Offset.zero;
  bool _decided = false;
  bool _sideways = false;
  bool _listScrolled = false;
  bool _dragging = false;
  double _dx = 0;

  static const _decideAfter = 14.0;

  void _reset() {
    _pointer = null;
    _decided = false;
    _sideways = false;
    _listScrolled = false;
  }

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.onChanged == null) return;
    _pointer = e.pointer;
    _start = e.position;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final d = e.position - _start;
    if (!_decided && d.distance > _decideAfter) {
      _decided = true;
      _sideways = d.dx.abs() > d.dy.abs() * 1.4;
    }
    if (!_decided || !_sideways || _listScrolled) return;
    final next = KindSwipe.step(widget.kind, d.dx < 0 ? 1 : -1);
    // Past the first or last kind it only gives a little.
    setState(() {
      _dragging = true;
      _dx = d.dx * (next == null ? .15 : .45);
    });
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    final d = e.position - _start;
    final width = context.size?.width ?? 360;
    final swiped = _decided &&
        _sideways &&
        !_listScrolled &&
        d.dx.abs() > math.max(56.0, width * .18);
    _reset();
    final next = swiped ? KindSwipe.step(widget.kind, d.dx < 0 ? 1 : -1) : null;
    if (next != null) {
      HapticFeedback.selectionClick();
      widget.onChanged!(next);
      // The new kind comes in from the side the finger went towards.
      setState(() {
        _dragging = true;
        _dx = d.dx < 0 ? width * .12 : -width * .12;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _dragging = false;
            _dx = 0;
          });
        }
      });
    } else {
      setState(() {
        _dragging = false;
        _dx = 0;
      });
    }
  }

  void _cancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _reset();
    setState(() {
      _dragging = false;
      _dx = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _cancel,
      child: NotificationListener<ScrollStartNotification>(
        onNotification: (n) {
          if (n.metrics.axis == Axis.horizontal && _pointer != null) {
            _listScrolled = true;
            if (_dx != 0) setState(() => _dx = 0);
          }
          return false;
        },
        child: AnimatedContainer(
          duration: _dragging
              ? Duration.zero
              : AppMotion.duration(context, AppMotion.medium),
          curve: AppMotion.standard,
          transform: Matrix4.translationValues(_dx, 0, 0),
          child: widget.child,
        ),
      ),
    );
  }
}
