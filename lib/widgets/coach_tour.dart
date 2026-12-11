import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/guest_service.dart';
import '../utils/l10n.dart';

/// One stop of a [CoachTour]: the widget to point at, a short title and one
/// short line saying what it does.
class CoachStep {
  const CoachStep({
    required this.target,
    required this.title,
    required this.text,
    this.icon,
  });

  final GlobalKey target;
  final String title;
  final String text;
  final IconData? icon;
}

/// A short "how to use this page" tour. The page dims, the part being
/// explained stays lit inside a glowing ring, and a card says what it does.
/// Every stop can be skipped or gone back to; each page's tour runs once
/// per user (guest or account) on this phone, and Settings can bring all
/// of them back.
class CoachTour {
  CoachTour._();

  static const _prefix = 'coach_tour_done_';

  /// The tour on screen, if any. Asked of the route itself rather than
  /// kept as a flag: a page replaced while its tour was open never
  /// finishes that tour, and a flag would then block every later one.
  static _CoachRoute? _open;
  static bool get _showing => _open?.isActive ?? false;

  /// Whose tours these are: each user on the phone sees them once.
  static String _scope() {
    try {
      return GuestService.hasActiveWorkspace ? GuestService.workspaceScope : '';
    } catch (_) {
      return '';
    }
  }

  static String _key(String id) {
    final scope = _scope();
    return scope.isEmpty ? '$_prefix$id' : '$_prefix$scope:$id';
  }

  static Future<bool> isDone(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // A tour seen before tours were kept per user counts as seen, so
      // nobody who already saw it is shown it again.
      return (prefs.getBool(_key(id)) ?? false) ||
          (prefs.getBool('$_prefix$id') ?? false);
    } catch (_) {
      // No preferences (tests, broken storage): never block the page.
      return true;
    }
  }

  /// Settings > "Show the tour again": every page shows its tour once more.
  static Future<void> resetAll() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().where((k) => k.startsWith(_prefix))) {
      await prefs.remove(key);
    }
  }

  /// Shows tour [id] unless it was seen before. Stops whose widget is not
  /// on screen are left out; finishing or skipping both count as seen.
  /// With [scroll] the page is scrolled to each stop instead, so stops
  /// below the fold of a long page (Settings on a small phone) are kept.
  static Future<void> maybeShow(
    BuildContext context, {
    required String id,
    required List<CoachStep> steps,
    bool scroll = false,
  }) async {
    if (_showing || await isDone(id) || !context.mounted) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    // Only parts that are fully on screen right now.
    final height = MediaQuery.sizeOf(context).height;
    final visible = steps.where((s) {
      if (scroll && _rectOf(s.target) != null) return true;
      final r = _rectOf(s.target);
      return r != null && r.top >= 0 && r.bottom <= height;
    }).toList();
    if (visible.isEmpty) return;
    final route = _CoachRoute(visible, scroll: scroll);
    _open = route;
    final key = _key(id);
    try {
      await Navigator.of(context).push(route);
    } catch (_) {
      // A tour must never break the page under it.
    } finally {
      if (identical(_open, route)) _open = null;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, true);
    } catch (_) {}
  }

  static Rect? _rectOf(GlobalKey key) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    if (box.size.isEmpty) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }
}

class _CoachRoute extends PageRoute<void> {
  _CoachRoute(this.steps, {this.scroll = false});

  final List<CoachStep> steps;
  final bool scroll;

  @override
  bool get opaque => false;

  @override
  bool get barrierDismissible => false;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 260);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation,
          Animation<double> secondaryAnimation) =>
      // "Reduce motion": the tour just appears.
      MediaQuery.disableAnimationsOf(context)
          ? _CoachOverlay(steps: steps, scroll: scroll)
          : FadeTransition(
              opacity: animation,
              child: _CoachOverlay(steps: steps, scroll: scroll));
}

class _CoachOverlay extends StatefulWidget {
  const _CoachOverlay({required this.steps, this.scroll = false});

  final List<CoachStep> steps;
  final bool scroll;

  @override
  State<_CoachOverlay> createState() => _CoachOverlayState();
}

class _CoachOverlayState extends State<_CoachOverlay>
    with SingleTickerProviderStateMixin {
  int _index = 0;
  bool _revealing = false;
  late final AnimationController _move = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 380))
    ..value = 1;
  Rect? _from;
  Rect? _to;

  @override
  void initState() {
    super.initState();
    _to = _targetRect(0);
  }

  @override
  void dispose() {
    _move.dispose();
    super.dispose();
  }

  /// Scrolls the page under the tour until stop [i] is fully in view.
  Future<void> _reveal(int i) async {
    final target = widget.steps[i].target.currentContext;
    final rect = CoachTour._rectOf(widget.steps[i].target);
    if (target == null || rect == null) return;
    final height = MediaQuery.sizeOf(context).height;
    if (rect.top >= 0 && rect.bottom <= height) return;
    final still = MediaQuery.disableAnimationsOf(context);
    try {
      await Scrollable.ensureVisible(target,
          alignment: 0.5,
          duration: still ? Duration.zero : const Duration(milliseconds: 300),
          curve: Curves.easeInOutCubic);
      await WidgetsBinding.instance.endOfFrame;
    } catch (_) {
      // Not inside a scrollable: measure it where it is.
    }
  }

  Rect? _targetRect(int i) {
    final rect = CoachTour._rectOf(widget.steps[i].target);
    return rect?.inflate(8);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // "Reduce motion": the ring jumps instead of gliding.
    _move.duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 380);
  }

  Future<void> _go(int next, {int by = 1}) async {
    if (next < 0) return;
    if (next >= widget.steps.length) {
      Navigator.of(context).pop();
      return;
    }
    if (widget.scroll) {
      // A second tap while the page scrolls must not skip a stop.
      if (_revealing) return;
      _revealing = true;
      try {
        await _reveal(next);
      } finally {
        _revealing = false;
      }
    }
    if (!mounted) return;
    final rect = _targetRect(next);
    if (rect == null) {
      // That part scrolled away or closed: move on past it.
      _go(next + by, by: by);
      return;
    }
    setState(() {
      _from = _current;
      _to = rect;
      _index = next;
    });
    _move.forward(from: 0);
  }

  Rect? get _current {
    final t = Curves.easeInOutCubic.transform(_move.value);
    if (_from == null || _to == null) return _to;
    return Rect.lerp(_from, _to, t);
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.steps[_index];
    final last = _index == widget.steps.length - 1;
    final size = MediaQuery.sizeOf(context);
    void next() => _go(_index + 1);
    void back() => _go(_index - 1, by: -1);
    return PopScope(
      // The system back always leaves the tour.
      canPop: true,
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.arrowRight): next,
          const SingleActivator(LogicalKeyboardKey.enter): next,
          const SingleActivator(LogicalKeyboardKey.space): next,
          const SingleActivator(LogicalKeyboardKey.arrowLeft): back,
          const SingleActivator(LogicalKeyboardKey.escape): () =>
              Navigator.of(context).pop(),
        },
        child: Focus(
          autofocus: true,
          child: Material(
            type: MaterialType.transparency,
            child: AnimatedBuilder(
              animation: _move,
              builder: (context, _) {
                // The ring always stays on screen, even round full-width parts.
                final raw = _current ?? Rect.zero;
                final hole = Rect.fromLTRB(
                  raw.left.clamp(6.0, size.width - 6),
                  raw.top.clamp(6.0, size.height - 6),
                  raw.right.clamp(6.0, size.width - 6),
                  raw.bottom.clamp(6.0, size.height - 6),
                );
                final below = hole.center.dy < size.height * .55;
                return Stack(children: [
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _go(_index + 1),
                      child: CustomPaint(painter: _HolePainter(hole)),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    top: below
                        ? (hole.bottom + 16)
                            .clamp(0, size.height - 240)
                            .toDouble()
                        : null,
                    bottom: below
                        ? null
                        : (size.height - hole.top + 16)
                            .clamp(0, size.height - 240)
                            .toDouble(),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: _card(context, step, last),
                      ),
                    ),
                  ),
                ]);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(BuildContext context, CoachStep step, bool last) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 12, 10),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: .25),
              blurRadius: 24,
              offset: const Offset(0, 10)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: .14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(step.icon ?? Icons.touch_app_rounded,
                  size: 20, color: scheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(step.title,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w800)),
            ),
            Text('${_index + 1}/${widget.steps.length}',
                style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant)),
            // Leaving the tour is always one tap away.
            IconButton(
              key: const ValueKey('tour-close'),
              tooltip: T.get('tourSkip'),
              visualDensity: VisualDensity.compact,
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
          ]),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text(step.text,
                style: const TextStyle(fontSize: 15, height: 1.35)),
          ),
          const SizedBox(height: 10),
          Row(children: [
            for (var i = 0; i < widget.steps.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: const EdgeInsets.only(right: 5),
                width: i == _index ? 18 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: i == _index ? scheme.primary : scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            const Spacer(),
            if (_index == 0)
              TextButton(
                key: const ValueKey('tour-skip'),
                onPressed: () => Navigator.of(context).pop(),
                child: Text(T.get('tourSkip')),
              )
            else
              TextButton(
                key: const ValueKey('tour-back'),
                onPressed: () => _go(_index - 1, by: -1),
                child: Text(T.get('tourBack')),
              ),
            const SizedBox(width: 4),
            FilledButton(
              onPressed: () => _go(_index + 1),
              child: Text(T.get(last ? 'tourDone' : 'tourNext')),
            ),
          ]),
        ],
      ),
    );
  }
}

/// Dims everything except [hole], which gets a soft white ring.
class _HolePainter extends CustomPainter {
  _HolePainter(this.hole);

  final Rect hole;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = Radius.circular(
        lerpDouble(12, 24, (hole.shortestSide / 120).clamp(0.0, 1.0))!);
    final cut = RRect.fromRectAndRadius(hole, radius);
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(cut);
    canvas.drawPath(dim, Paint()..color = Colors.black.withValues(alpha: .62));
    canvas.drawRRect(
        cut,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = Colors.white.withValues(alpha: .9));
  }

  @override
  bool shouldRepaint(_HolePainter old) => old.hole != hole;
}
