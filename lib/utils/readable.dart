import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Colours that can be read: text on a coloured surface, and coloured text.
abstract final class Readable {
  /// WCAG contrast between two opaque colours (1 to 21).
  static double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (math.max(la, lb) + .05) / (math.min(la, lb) + .05);
  }

  /// White or black, whichever reads better on [surface]. One of the two
  /// always reaches 4.5:1; with a softer black some colours would miss it.
  static Color inkOn(Color surface) =>
      contrast(Colors.white, surface) >= contrast(Colors.black, surface)
          ? Colors.white
          : Colors.black;

  /// [color] made darker, hue kept, until white text on it reaches [ratio].
  static Color underWhite(Color color, {double ratio = 4.5}) {
    var hsl = HSLColor.fromColor(color);
    while (contrast(hsl.toColor(), Colors.white) < ratio && hsl.lightness > 0) {
      hsl = hsl.withLightness((hsl.lightness - .01).clamp(0.0, 1.0));
    }
    return hsl.toColor();
  }

  /// [color] moved lighter (on a dark page) or darker until it stands out
  /// from [ground] as a picture has to, hue kept.
  static Color on(Color ground, Color color,
      {required bool lighten, double ratio = 3}) {
    var hsl = HSLColor.fromColor(color);
    while (contrast(hsl.toColor(), ground) < ratio &&
        hsl.lightness > 0 &&
        hsl.lightness < 1) {
      hsl = hsl.withLightness(
          (hsl.lightness + (lighten ? .01 : -.01)).clamp(0.0, 1.0));
    }
    return hsl.toColor();
  }

  /// Text in the colour of money coming in or going out.
  static Color income(Brightness b) =>
      b == Brightness.dark ? const Color(0xFF3CC781) : const Color(0xFF14784A);
  static Color expense(Brightness b) =>
      b == Brightness.dark ? const Color(0xFFFF7A7E) : const Color(0xFFC42B32);

  /// Whether the system text size is large enough that side by side pieces
  /// should go under each other instead.
  static bool largeText(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(10) >= 13;
}
