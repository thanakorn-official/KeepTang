import 'package:flutter/material.dart';

/// The edge of a filled field: a box, drawn only where it says something
/// (the field in use, a mistake).
///
/// Not an "outline" in Material's sense, so the label moves up inside the
/// field. With [OutlineInputBorder] it sat across the field's top edge, half
/// on its fill and half off it.
class BoxInputBorder extends InputBorder {
  const BoxInputBorder({
    super.borderSide = BorderSide.none,
    this.radius = 10,
  });

  final double radius;

  @override
  bool get isOutline => false;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  BoxInputBorder copyWith({BorderSide? borderSide, double? radius}) =>
      BoxInputBorder(
        borderSide: borderSide ?? this.borderSide,
        radius: radius ?? this.radius,
      );

  @override
  BoxInputBorder scale(double t) =>
      BoxInputBorder(borderSide: borderSide.scale(t), radius: radius * t);

  BoxInputBorder _between(BoxInputBorder from, BoxInputBorder to, double t) =>
      BoxInputBorder(
        borderSide: BorderSide.lerp(from.borderSide, to.borderSide, t),
        radius: from.radius + (to.radius - from.radius) * t,
      );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) =>
      a is BoxInputBorder ? _between(a, this, t) : super.lerpFrom(a, t);

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) =>
      b is BoxInputBorder ? _between(this, b, t) : super.lerpTo(b, t);

  RRect _box(Rect rect) =>
      RRect.fromRectAndRadius(rect, Radius.circular(radius));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_box(rect).deflate(borderSide.width));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_box(rect));

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0.0,
    double gapPercentage = 0.0,
    TextDirection? textDirection,
  }) {
    if (borderSide.style == BorderStyle.none || borderSide.width == 0) return;
    canvas.drawRRect(
        _box(rect).deflate(borderSide.width / 2), borderSide.toPaint());
  }

  @override
  bool operator ==(Object other) =>
      other is BoxInputBorder &&
      other.borderSide == borderSide &&
      other.radius == radius;

  @override
  int get hashCode => Object.hash(borderSide, radius);
}
