import 'package:flutter/material.dart';

import '../utils/app_tokens.dart';

/// Draws a frame around the control the keyboard is on, everywhere in the
/// app. It shows only while keys are used (never for touch or mouse), so a
/// phone looks the same as before.
class FocusFrame extends StatefulWidget {
  const FocusFrame({super.key, required this.child});

  final Widget child;

  @override
  State<FocusFrame> createState() => _FocusFrameState();
}

class _FocusFrameState extends State<FocusFrame> {
  final _area = GlobalKey();
  final _rect = ValueNotifier<Rect?>(null);
  bool _following = false;

  FocusManager get _focus => FocusManager.instance;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
    _focus.addHighlightModeListener(_modeChanged);
  }

  @override
  void dispose() {
    _focus.removeListener(_changed);
    _focus.removeHighlightModeListener(_modeChanged);
    _rect.dispose();
    super.dispose();
  }

  void _modeChanged(FocusHighlightMode _) => _changed();

  /// The focused control, or null for a whole page or a text field (which
  /// has a frame of its own).
  FocusNode? get _node {
    if (_focus.highlightMode != FocusHighlightMode.traditional) return null;
    final node = _focus.primaryFocus;
    final context = node?.context;
    if (node == null || node is FocusScopeNode || context == null) return null;
    if (!context.mounted || node.skipTraversal) return null;
    if (context.widget is EditableText ||
        context.findAncestorWidgetOfExactType<EditableText>() != null) {
      return null;
    }
    return node;
  }

  void _changed() {
    if (!mounted) return;
    if (_node == null) {
      _rect.value = null;
    } else {
      if (!_following) _follow();
      WidgetsBinding.instance.ensureVisualUpdate();
    }
  }

  /// The control can move while it is focused (scrolling, a sheet sliding
  /// in), so it is measured after each frame that is drawn anyway. It asks
  /// for no frames of its own: a page that stands still stays still.
  void _follow() {
    _following = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _following = false;
      if (!mounted) return;
      _measure();
      if (_node != null) _follow();
    });
  }

  void _measure() {
    final node = _node;
    final area = _area.currentContext?.findRenderObject();
    if (node == null || area is! RenderBox || !area.hasSize) {
      _rect.value = null;
      return;
    }
    final rect = node.rect;
    final whole = area.localToGlobal(Offset.zero) & area.size;
    // Something that fills the page is not a control.
    final fills = rect.width >= whole.width - 1 && rect.height > 200;
    _rect.value = rect.isEmpty || fills || !rect.overlaps(whole)
        ? null
        : rect.shift(-whole.topLeft);
  }

  @override
  Widget build(BuildContext context) => Stack(
        key: _area,
        fit: StackFit.passthrough,
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _FramePainter(_rect, Theme.of(context).colorScheme),
              ),
            ),
          ),
        ],
      );
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.rect, this.scheme) : super(repaint: rect);

  final ValueNotifier<Rect?> rect;
  final ColorScheme scheme;

  @override
  void paint(Canvas canvas, Size size) {
    final at = rect.value;
    if (at == null) return;
    final frame = RRect.fromRectAndRadius(
        at.inflate(2).intersect((Offset.zero & size).deflate(2)),
        const Radius.circular(AppRadius.md + 2));
    // Two lines, dark and light, so it is seen on any colour under it.
    canvas.drawRRect(
        frame,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = scheme.surface);
    canvas.drawRRect(
        frame,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = scheme.onSurface);
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.scheme != scheme;
}
