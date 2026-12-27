import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../utils/app_tokens.dart';

bool _reduceMotion(BuildContext context) {
  if (MediaQuery.maybeOf(context) == null) return false;
  return MediaQuery.disableAnimationsOf(context);
}

/// ค่อยๆ แสดง [child] แบบ fade และเลื่อนขึ้นเล็กน้อยตามลำดับ [index]
/// โดยจำกัดจำนวนรายการที่หน่วงเวลาไว้ไม่เกิน 8 เพื่อไม่ให้รอนาน
/// และจะคืน [child] ตรงๆ เมื่อผู้ใช้เปิดโหมดลดการเคลื่อนไหว
class StaggeredEntrance extends StatelessWidget {
  const StaggeredEntrance({
    super.key,
    required this.index,
    required this.child,
    this.duration,
    this.curve = AppMotion.standard,
    this.offsetY = 0.04,
  });

  final int index;
  final Widget child;
  final Duration? duration;
  final Curve curve;
  final double offsetY;

  @override
  Widget build(BuildContext context) {
    if (_reduceMotion(context)) return child;

    final delay = AppMotion.staggerDelay(context, index);
    final total = (duration ?? AppMotion.medium) + delay;
    if (total == Duration.zero) return child;

    final start = delay.inMilliseconds / total.inMilliseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: total,
      curve: Interval(start, 1.0, curve: curve),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: FractionalTranslation(
          translation: Offset(0, (1.0 - value) * offsetY),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// ห่อ [AnimatedSwitcher] ด้วยค่า duration และ curve กลางจาก [AppMotion]
/// เหมาะสำหรับสลับระหว่าง skeleton กับเนื้อหาจริง แท็บ หรือสถานะต่างๆ
class FadeSwitcher extends StatelessWidget {
  const FadeSwitcher({
    super.key,
    required this.child,
    this.duration,
    this.switchInCurve = AppMotion.standard,
    this.switchOutCurve = AppMotion.standard,
    this.layoutBuilder = AnimatedSwitcher.defaultLayoutBuilder,
    this.transitionBuilder,
  });

  final Widget child;
  final Duration? duration;
  final Curve switchInCurve;
  final Curve switchOutCurve;
  final AnimatedSwitcherLayoutBuilder layoutBuilder;
  final AnimatedSwitcherTransitionBuilder? transitionBuilder;

  @override
  Widget build(BuildContext context) {
    if (_reduceMotion(context)) return child;

    return AnimatedSwitcher(
      duration: duration ?? AppMotion.medium,
      reverseDuration: duration ?? AppMotion.short,
      switchInCurve: switchInCurve,
      switchOutCurve: switchOutCurve,
      layoutBuilder: layoutBuilder,
      transitionBuilder:
          transitionBuilder ?? AnimatedSwitcher.defaultTransitionBuilder,
      child: child,
    );
  }
}

/// แสดงตัวเลขที่นับเปลี่ยนไปยัง [value] ใหม่อย่างนุ่มนวลผ่าน [formatter]
/// โดยข้ามแอนิเมชันเมื่อผู้ใช้เปิดโหมดลดการเคลื่อนไหว
class AnimatedAmountText extends StatelessWidget {
  const AnimatedAmountText({
    super.key,
    required this.value,
    required this.formatter,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow,
    this.duration,
    this.curve = AppMotion.standard,
  });

  final double value;
  final String Function(double value) formatter;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  final Duration? duration;
  final Curve curve;

  @override
  Widget build(BuildContext context) {
    if (_reduceMotion(context)) {
      return Text(
        formatter(value),
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: value, end: value),
      duration: duration ?? AppMotion.medium,
      curve: curve,
      builder: (context, animatedValue, _) => Text(
        formatter(animatedValue),
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      ),
    );
  }
}

/// ปุ่มกดที่ย่อขนาดลงเล็กน้อยตอนแตะ พร้อม haptic feedback เบาๆ
/// รักษา semantics แบบปุ่ม รองรับการโฟกัสด้วยคีย์บอร์ด และบังคับขนาดพื้นที่แตะขั้นต่ำ 48dp
/// โดยยังคงส่งต่อ constraints จาก parent ไปยัง [child] ครบถ้วน
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scaleDown = 0.97,
    this.enabled = true,
    this.semanticLabel,
    this.enableHaptic = true,
    this.minSize = AppSizes.minTapSize,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scaleDown;
  final bool enabled;
  final String? semanticLabel;
  final bool enableHaptic;
  final Size minSize;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _pressed = false;
  bool _focused = false;

  bool get _isInteractive =>
      widget.enabled && (widget.onTap != null || widget.onLongPress != null);

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  void _handleTap() {
    if (!_isInteractive) return;
    if (widget.enableHaptic) {
      HapticFeedback.selectionClick();
    }
    widget.onTap?.call();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = _reduceMotion(context);
    final content = reduceMotion
        ? widget.child
        : AnimatedScale(
            scale: (_pressed && _isInteractive) ? widget.scaleDown : 1.0,
            duration: AppMotion.short,
            curve: AppMotion.standard,
            child: widget.child,
          );

    final boxed = _MinTapBox(
      minSize: widget.minSize,
      child: content,
    );

    // คงโครงสร้าง DecoratedBox ไว้เสมอเพื่อไม่ให้ child subtree ถูก unmount เมื่อ focus เปลี่ยน
    final focusableChild = DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: (_focused && _isInteractive)
          ? BoxDecoration(
              borderRadius: AppRadius.circularSm,
              border: Border.all(
                color: Theme.of(context).colorScheme.primary,
                width: AppElevation.focusedBorderWidth,
              ),
            )
          : const BoxDecoration(),
      child: boxed,
    );

    return Semantics(
      button: true,
      enabled: _isInteractive,
      label: widget.semanticLabel,
      child: FocusableActionDetector(
        enabled: _isInteractive,
        onShowFocusHighlight: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              if (widget.onTap != null) _handleTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _isInteractive && widget.onTap != null ? _handleTap : null,
          onLongPress: _isInteractive ? widget.onLongPress : null,
          onTapDown: _isInteractive ? (_) => _setPressed(true) : null,
          onTapUp: _isInteractive ? (_) => _setPressed(false) : null,
          onTapCancel: _isInteractive ? () => _setPressed(false) : null,
          child: focusableChild,
        ),
      ),
    );
  }
}

/// บังคับขนาดขั้นต่ำ [minSize] ให้พื้นที่แตะ โดยส่ง [constraints] จาก parent
/// ไปยัง [child] ตรงๆ และจัด [child] ไว้กึ่งกลางเมื่อขนาดเล็กกว่า [minSize]
class _MinTapBox extends SingleChildRenderObjectWidget {
  const _MinTapBox({
    required this.minSize,
    required super.child,
  });

  final Size minSize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMinTapBox(minSize: minSize);

  @override
  void updateRenderObject(
      BuildContext context, covariant _RenderMinTapBox renderObject) {
    renderObject.minSize = minSize;
  }
}

class _RenderMinTapBox extends RenderShiftedBox {
  _RenderMinTapBox({required Size minSize})
      : _minSize = minSize,
        super(null);

  Size _minSize;
  Size get minSize => _minSize;
  set minSize(Size value) {
    if (_minSize == value) return;
    _minSize = value;
    markNeedsLayout();
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      math.max(super.computeMinIntrinsicWidth(height), _minSize.width);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      math.max(super.computeMaxIntrinsicWidth(height), _minSize.width);

  @override
  double computeMinIntrinsicHeight(double width) =>
      math.max(super.computeMinIntrinsicHeight(width), _minSize.height);

  @override
  double computeMaxIntrinsicHeight(double width) =>
      math.max(super.computeMaxIntrinsicHeight(width), _minSize.height);

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) {
      return constraints.constrain(_minSize);
    }

    final childSize = child.getDryLayout(constraints);
    return constraints.constrain(
      Size(
        math.max(childSize.width, _minSize.width),
        math.max(childSize.height, _minSize.height),
      ),
    );
  }

  @override
  double? computeDryBaseline(
      covariant BoxConstraints constraints, TextBaseline baseline) {
    final child = this.child;
    if (child == null) return null;

    final childBaseline = child.getDryBaseline(constraints, baseline);
    if (childBaseline == null) return null;

    final size = getDryLayout(constraints);
    final childSize = child.getDryLayout(constraints);
    return childBaseline + (size.height - childSize.height) / 2.0;
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.constrain(_minSize);
      return;
    }

    child.layout(constraints, parentUsesSize: true);
    size = constraints.constrain(
      Size(
        math.max(child.size.width, _minSize.width),
        math.max(child.size.height, _minSize.height),
      ),
    );

    final childParentData = child.parentData! as BoxParentData;
    childParentData.offset = Offset(
      (size.width - child.size.width) / 2.0,
      (size.height - child.size.height) / 2.0,
    );
  }
}
